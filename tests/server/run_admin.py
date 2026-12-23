"""lumiserverctl: the changes of a server, of one that stands and of one that serves.
Run: python -I tests/server/run_admin.py [--no-build]

What it is for: a change that does not run is taken back, and no secret comes out. Last line: ADMIN OK."""

from concurrent.futures import ThreadPoolExecutor
import ctypes
from ctypes import wintypes
import json
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_server as base
import run_supervisor as supervisor
from run_server import check, token, wait_for

WORK = base.WORK = supervisor.WORK = base.OUT / 'admin'
CONTROL = base.ROOT / 'bin' / 'lumiserverctl.exe'
NOTES, NEXT_NOTES = base.OUT / 'notes' / 'notes.fpl', base.OUT / 'notes.next' / 'notes.fpl'
OTHER_SECRET = 'another-signing-secret-of-the-tests-987654321'
kernel = ctypes.WinDLL('kernel32', use_last_error=True)
kernel.CreateFileW.restype = wintypes.HANDLE
outputs = []


def control(config, *words, given='', services=None, plain=False):
    """the exit code and the answer"""
    command = [str(CONTROL), *map(str, words), '--config', str(config)]
    command += ['--services', str(services)] if services else []
    command += [] if plain else ['--json']
    run = subprocess.run(command, input=given.encode(), capture_output=True, timeout=120, env=base.ENVIRONMENT)
    text = run.stdout.decode('utf-8', 'replace')
    outputs.append(text + run.stderr.decode('utf-8', 'replace'))
    if plain:
        return run.returncode, text
    try:
        return run.returncode, json.loads(text)
    except ValueError:
        return run.returncode, {'text': text, 'errors': [text]}


def files_of(folder):
    return {str(path.relative_to(folder)): path.read_bytes() for path in folder.rglob('*') if path.is_file()}


class Administered(supervisor.Supervised):
    """under a supervisor, with a services folder of its own"""

    def __init__(self, name, **options):
        self.services = WORK / (name + '-services')
        self.services.mkdir(parents=True)
        shutil.copy(base.OUT / 'service' / 'customers.fpl', self.services)
        super().__init__(name, services_folder=self.services, **options)
        self.process_number = self.wait_for_worker()

    def control(self, *words, **options):
        return control(self.config, *words, **options)

    def change(self, *words, **options):
        """a change that is to work; the port is another one after it"""
        code, answer = self.control(*words, **options)
        self.process_number = self.wait_for_worker()
        return code == 0 and answer['result'] == 'done', answer

    def state(self):
        return self.config.read_bytes(), files_of(self.services)


def settings_file(folder, title):
    path = folder / f'{title}.json'
    path.write_text(json.dumps({'Title': title}), encoding='utf-8')
    return path


def test_new_installation():
    """without a supervisor only the files change, step by step from nothing"""
    folder = WORK / 'new'
    folder.mkdir(parents=True)
    config, services = folder / 'server.json', folder / 'services'
    run = lambda *words, **options: control(config, *words, services=services, **options)

    code, answer = run('db', 'set', 'main', '--uri', folder / 'erp.db', '--max-pool', '3')
    check(code == 0 and json.loads(config.read_text(encoding='utf-8'))['databases']['main']['maxPool'] == 3,
          'new: the first database', str(answer))
    code, answer = run('db', 'set', 'main', '--uri', f'postgresql://app:{base.PLAIN_PASSWORD}@db/erp')
    check(code == 1 and base.PLAIN_PASSWORD not in config.read_text(encoding='utf-8'), 'new: no password in an address', str(answer))
    code, answer = run('db', 'set', 'main', '--secret', 'nowhere')
    check(code == 1 and answer['result'] == 'refused', 'new: a secret that is not there', str(answer))
    code, answer = run('secret', 'set', 'main-password', given=base.PLAIN_PASSWORD + '\r\n')
    kept = [path for path in files_of(folder).values() if base.PLAIN_PASSWORD.encode() in path or
            base.PLAIN_PASSWORD.encode('utf-16-le') in path]
    check(code == 0 and not kept, 'new: a secret is kept, not readable', str(answer))
    code, answer = run('db', 'set', 'main', '--secret', 'main-password')
    check(code == 0 and '"dpapi:main-password"' in config.read_text(encoding='utf-8'), 'new: and named', str(answer))

    before = config.read_bytes()
    code, answer = run('service', 'add', NOTES)
    check(code == 1 and 'Title' in str(answer['errors']) and config.read_bytes() == before and
          not (services / 'notes.fpl').exists() and not (folder / 'services.next').exists(),
          'new: a service without its settings is refused', str(answer))
    code, answer = run('service', 'add', NOTES, '--settings', settings_file(folder, 'first'), '--dry-run')
    check(code == 0 and answer['result'] == 'checked' and config.read_bytes() == before and
          not (services / 'notes.fpl').exists(), 'new: --dry-run changes nothing', str(answer))
    code, answer = run('service', 'add', NOTES, '--settings', settings_file(folder, 'first'))
    check(code == 0 and (services / 'notes.fpl').exists() and 'services' in answer['changed'],
          'new: a service', str(answer))
    check(list(json.loads(config.read_text(encoding='utf-8'))) == ['databases', 'services'], 'new: the order of the keys stays')
    check(run('service', 'add', NOTES)[0] == 1 and run('service', 'remove', 'nobody')[0] == 1, 'new: twice, and one that is not there')
    code, answer = run('service', 'list')
    check(code == 0 and answer['services'][0]['name'] == 'notes', 'new: the list', str(answer))

    check(run('start')[0] == 1 and run('status')[1] == {'state': 'none'}, 'new: nothing runs')
    for words in ([], ['delete'], ['db'], ['db', 'set'], ['service', 'add'], ['log', '--level', 'loud'], ['status', '--level', 'info'],
                  ['db', 'set', 'main', '--max-pool', 'many'], ['log', '--since', 'monday']):
        check(run(*words)[0] == 3, f'new: a wrong command line: {" ".join(words) or "nothing"}')

    config.write_text('{"listen": ', encoding='utf-8')
    check(run('db', 'set', 'main', '--max-pool', '5')[0] == 1 and config.read_text(encoding='utf-8') == '{"listen": ',
          'new: a broken file is not written over')


def test_history():
    folder = WORK / 'history'
    folder.mkdir(parents=True)
    config = folder / 'server.json'
    config.write_text(json.dumps({'databases': {'main': {'uri': 'erp.db', 'maxPool': 1}}}), encoding='utf-8')
    pool = lambda: json.loads(config.read_text(encoding='utf-8'))['databases']['main']['maxPool']
    run = lambda *words: control(config, *words, services=folder / 'services')
    for size in range(2, 25):
        assert run('db', 'set', 'main', '--max-pool', size)[0] == 0
    check(len(list((folder / 'history').iterdir())) == 20, 'history: the last twenty')
    changes = run('history')[1]['changes']
    check(changes[0]['action'] == 'db set main' and changes[0]['changed'] == ['databases.main.maxPool'] and changes[0]['user'],
          'history: who changed what', str(changes[0]))
    check(run('rollback')[0] == 0 and pool() == 23, 'history: rollback takes the last change back', str(pool()))
    check(run('rollback', changes[4]['before'])[0] == 0 and pool() == 19, 'history: or goes to one of them', str(pool()))
    check(run('rollback', '..\\server')[0] == 1 and run('rollback', '20200101')[0] == 1, 'history: only to one of them')
    # somebody else's change: Windows keeps two from having the file
    handle = kernel.CreateFileW(str(config) + '.lock', 0x40000000, 0, None, 2, 0x04000000, None)
    code, answer = run('db', 'set', 'main', '--max-pool', '9')
    kernel.CloseHandle(wintypes.HANDLE(handle))
    check(code == 1 and 'under way' in str(answer['errors']), 'history: one change at a time', str(answer))


def test_services():
    server = Administered('services')
    try:
        first = server.process_number
        with ThreadPoolExecutor(1) as pool:
            slow = pool.submit(server.call, 'GET', '/trouble/sleep/1500')
            time.sleep(0.4)
            fine, answer = server.change('service', 'add', NOTES, '--settings', settings_file(server.folder, 'first'))
            check(slow.result()[0] == 200, 'services: the request under way is answered')
        check(fine and answer['server'] == 'running' and server.process_number != first, 'services: add', str(answer))
        check(server.call('GET', '/notes/first')[1] == {'Text': 'first'} and server.call('GET', '/customers')[0] == 200,
              'services: it serves, the others too')
        code, listed = server.control('service', 'list')
        check(code == 0 and {'notes', 'customers', 'trouble'} == {service['name'] for service in listed['services']}, 'services: list')

        fine, answer = server.change('service', 'replace', NEXT_NOTES)
        warnings = ' '.join(answer['warnings'])
        check(fine and server.call('GET', '/notes/first')[1] == {'Text': 'next first'} and
              server.call('GET', '/notes/last')[0] == 404, 'services: replace', str(answer))
        check('GET /notes/last is there no more' in warnings and 'TLongNote' in warnings, 'services: and says what is different', warnings)
        fine, answer = server.change('rollback')
        check(fine and server.call('GET', '/notes/last')[0] == 200, 'services: rollback brings the build of before', str(answer))

        fine, _ = server.change('service', 'disable', 'notes')
        check(fine and server.call('GET', '/notes/first')[0] == 404, 'services: disable')
        fine, _ = server.change('service', 'enable', 'notes')
        check(fine and server.call('GET', '/notes/first')[0] == 200, 'services: enable')
        fine, answer = server.change('service', 'remove', 'notes')
        check(fine and not (server.services / 'notes.fpl').exists() and server.call('GET', '/notes/first')[0] == 404 and
              server.call('GET', '/customers')[0] == 200, 'services: remove', str(answer))
        fine, answer = server.change('service', 'remove', 'trouble')
        check(fine and (server.services / 'customers.fpl').exists() and server.call('GET', '/customers')[0] == 200,
              'services: a package another service is in stays', str(answer))
        left = sorted(path.name for path in WORK.glob('services-services*'))
        check(left == ['services-services', 'services-services.prev'], 'services: nothing is left behind', str(left))
    finally:
        server.stop()


def test_taken_back():
    server = Administered('back')
    busy = socket.create_server(('127.0.0.1', 0))
    try:
        before = server.state()
        # nothing a check sees: the port is taken
        config = json.loads(server.config.read_text(encoding='utf-8'))
        config['listen']['port'] = busy.getsockname()[1]
        candidate = server.folder / 'busy.json'
        candidate.write_text(json.dumps(config), encoding='utf-8')
        first = server.process_number
        code, answer = server.control('apply', candidate)
        second = server.wait_for_worker()
        check(code == 2 and answer['result'] == 'taken back' and answer['errors'] and answer['server'] == 'as before',
              'back: a port that is taken', str(answer))
        check(server.state() == before and second == first and server.call('GET', '/customers')[0] == 200,
              'back: it went on serving with the configuration of before')

        code, answer = server.control('service', 'add', NOTES, '--settings', settings_file(server.folder, 'broken'))
        server.wait_for_worker()
        check(code == 2 and 'the notes are broken' in str(answer['errors']), 'back: a service that does not start',
              f'{code} {answer}')
        check(server.state() == before and server.call('GET', '/customers')[0] == 200, 'back: its package is gone again')

        folder = server.folder / 'coming'
        shutil.copytree(server.services, folder)
        shutil.copy(NOTES, folder)
        code, answer = server.control('apply', candidate, '--with-services', folder)
        server.wait_for_worker()
        check(code == 2 and server.state() == before and server.call('GET', '/customers')[0] == 200,
              'back: the services folder with it', f'{code} {answer}')

        code, answer = server.control('history')
        check([change['result'] for change in answer['changes']][0] == 'taken back', 'back: the record says so', str(answer))

        fine, _ = server.change('service', 'add', NOTES, '--settings', settings_file(server.folder, 'first'))
        assert fine
        config = json.loads(server.config.read_text(encoding='utf-8'))
        config['listen']['port'] = busy.getsockname()[1]
        candidate.write_text(json.dumps(config), encoding='utf-8')
        check(server.control('apply', candidate, '--with-services', folder)[0] == 2, 'back: once more')
        fine, answer = server.change('rollback')
        check(fine and server.state() == before, 'back: a change taken back does not cost the one before it', str(answer))

        # a program that keeps a file of the folder open: no renaming, all as before
        with open(server.services / 'customers.fpl', 'rb'):
            code, answer = server.control('service', 'add', NOTES, '--settings', settings_file(server.folder, 'first'))
        server.wait_for_worker()
        check(code == 1 and 'renamed' in str(answer) and server.state() == before and server.call('GET', '/customers')[0] == 200,
              'back: a folder somebody keeps busy', f'{code} {answer}')
    finally:
        busy.close()
        server.stop()


def test_secrets():
    server = Administered('secrets')
    try:
        code, answer = server.control('secret', 'set', 'signing', given=base.SIGNING_SECRET)
        check(code == 0 and 'dpapi:signing' in answer['server'], 'secrets: one nobody names yet', str(answer))
        config = json.loads(server.config.read_text(encoding='utf-8'))
        config['auth']['secret'] = 'dpapi:signing'
        candidate = server.folder / 'coming.json'
        candidate.write_text(json.dumps(config), encoding='utf-8')
        fine, answer = server.change('apply', candidate)
        check(fine and server.call('GET', '/customers')[0] == 200, 'secrets: the server reads it', str(answer))

        code, answer = server.control('secret', 'set', 'signing', given='short')
        server.wait_for_worker()
        check(code != 0 and server.call('GET', '/customers')[0] == 200, 'secrets: one that will not do is taken back', f'{code} {answer}')
        fine, answer = server.change('secret', 'set', 'signing', given=OTHER_SECRET)
        check(fine and server.call('GET', '/customers')[0] == 401 and
              server.call('GET', '/customers', bearer=token(secret=OTHER_SECRET))[0] == 200, 'secrets: another', str(answer))
        check(server.control('secret', 'set', '..\\other', given='x')[0] == 1 and server.control('secret', 'set', 'empty')[0] == 1,
              'secrets: a name that is none, an empty one')
    finally:
        server.stop()


def test_running():
    server = Administered('running')
    try:
        code, text = server.control('status', plain=True)
        check(code == 0 and text.startswith('running') and f':{server.port}' in text, 'running: status', text)
        first = server.process_number
        code, answer = server.control('db', 'set', 'main', '--max-pool', '6', '--no-restart')
        check(code == 0 and 'next start' in answer['server'] and server.wait_for_worker() == first, 'running: --no-restart', str(answer))
        check(server.control('service', 'add', NOTES, '--settings', settings_file(server.folder, 'first'), '--no-restart')[0] == 1,
              'running: but not for files that are in use')
        code, _ = server.control('restart')
        server.wait_for_worker(first)
        databases = server.control('db', 'list')[1]['databases']
        check(code == 0 and databases[0]['maxPool'] == 6 and 'idle' in databases[0], 'running: restart', str(databases))
        code, answer = server.control('db', 'test')
        check(code == 0 and answer['databases'][0]['ok'] and server.control('db', 'test', 'other')[0] == 1, 'running: db test', str(answer))

        _, _, answer = server.call('GET', '/trouble/raise')
        request = answer.getheader('X-Request-Id')
        lines = server.control('log', '--id', request)[1].get('lines', [])
        check(len(lines) >= 2 and all(request in line for line in lines), 'running: the log of a request', str(lines))
        lines = server.control('log', '--level', 'error', '--since', '5m')[1].get('lines', [])
        check(lines and all(' ERROR ' in line for line in lines), 'running: the log by level and time', str(lines))
        lines = server.control('log', '--lines', '5')[1]['lines']
        check(len(lines) == 5 and lines == sorted(lines, key=lambda line: line[:23]), 'running: the newest lines', str(lines))

        # the last service: nothing is left to serve, and the first one starts it again
        for name in ('trouble', 'customers'):
            code, answer = server.control('service', 'disable', name)
        check(code == 0 and server.ask('status')['state'] == 'stopped', 'running: nothing to serve', str(answer))
        fine, answer = server.change('service', 'enable', 'customers')
        check(fine and server.call('GET', '/customers')[0] == 200, 'running: and again something', str(answer))
        check(server.control('stop')[0] == 0 and server.ask('status')['state'] == 'stopped', 'running: stop')
        code, answer = server.control('db', 'set', 'main', '--max-pool', '7')
        check(code == 0 and server.ask('status')['state'] == 'stopped', 'running: one that is stopped stays so', str(answer))
        check(server.control('start')[0] == 0 and server.wait_for_worker(), 'running: start')
    finally:
        server.stop()


def test_folder_access():
    """an installation closes the services folder to the server's own services: the folder that takes its place too"""
    folder = WORK / 'access'
    services = folder / 'services'
    services.mkdir(parents=True)
    config = folder / 'server.json'
    config.write_text('{}', encoding='utf-8')
    for options in (['/inheritance:d'], ['/grant', f'{base.os.environ["USERNAME"]}:(OI)(CI)F'], ['/remove:g', '*S-1-5-11'],
                    ['/setintegritylevel', '(OI)(CI)M']):
        run = subprocess.run(['icacls', str(services), *options], capture_output=True)
        assert run.returncode == 0, run.stdout
    access = lambda path: subprocess.run(['icacls', str(path)], capture_output=True).stdout
    before = access(services)
    (services / 'below').mkdir()
    (services / 'below' / 'data.txt').write_text('data', encoding='utf-8')
    code, answer = control(config, 'service', 'add', NOTES, '--settings', settings_file(folder, 'first'), services=services)
    check(code == 0 and before.count(b'(OI)(CI)') >= 2 and b'(I)' not in before and access(services) == before,
          'access: the new folder is as closed as the old one', f'{answer} {before} {access(services)}')
    check(b'(I)(NW)' in access(services / 'notes.fpl'), 'access: and the package in it', str(access(services / 'notes.fpl')))
    check((services / 'below' / 'data.txt').read_text(encoding='utf-8') == 'data', 'access: folders in it come along')


def test_stranger():
    """a program of a lower level that took the supervisor's name before it: nothing it says is done"""
    folder = WORK / 'stranger'
    folder.mkdir(parents=True)
    config = folder / 'server.json'
    config.write_text('{}', encoding='utf-8')
    pipe = supervisor.Supervised.pipe.fget(type('Named', (), {'config': config}))
    script = folder / 'take_name.py'
    script.write_text('''import ctypes, sys, time
from ctypes import wintypes
kernel = ctypes.WinDLL('kernel32', use_last_error=True)
kernel.CreateNamedPipeW.restype = wintypes.HANDLE
handle = kernel.CreateNamedPipeW(sys.argv[1], 3, 6, 255, 65536, 65536, 0, None)
print('taken' if handle != wintypes.HANDLE(-1).value else ctypes.get_last_error(), flush=True)
time.sleep(60)
''', encoding='utf-8')
    taker = subprocess.Popen([str(supervisor.LEVEL), str(folder), sys.executable, '-I', str(script), pipe], stdout=subprocess.PIPE,
                             env=base.ENVIRONMENT)
    try:
        check(taker.stdout.readline().strip() == b'taken', 'stranger: has the name')
        code, answer = control(config, 'status')
        check(code == 4 and 'fewer rights' in str(answer), 'stranger: is not asked', f'{code} {answer}')
    finally:
        (folder / 'stop').touch()
        taker.wait(20)


def test_nothing_told():
    """after all the others"""
    written = [path.read_bytes() for pattern in ('*/changes.jsonl', '*/log/*.log', '*/output.txt', '*/history/*')
               for path in WORK.glob(pattern)]
    texts = ''.join(outputs) + b''.join(written).decode('utf-8', 'replace')
    check(len(written) > 20, 'told: there is something to look at')
    for name, secret in (('password', base.PLAIN_PASSWORD), ('signing secret', base.SIGNING_SECRET), ('other secret', OTHER_SECRET)):
        check(secret not in texts, f'told: the {name} nowhere')


def main():
    if '--no-build' not in sys.argv:
        folders = [base.ROOT / 'source' / 'server' / 'host', base.ROOT / 'source' / 'server' / 'ctl'] + \
            [base.HERE / name for name in ('service', 'worker', 'notes', 'notes.next')]
        with ThreadPoolExecutor(3) as pool:
            for folder, ok, text in pool.map(base.build, folders):
                check(ok, f'build: {folder.name}', text)
        if base.failures:
            return
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    tests = [test_new_installation, test_history, test_services, test_taken_back, test_secrets, test_running, test_folder_access,
             test_stranger]
    with ThreadPoolExecutor(4) as pool:
        for test, result in [(test, pool.submit(test)) for test in tests]:
            try:
                result.result()
            except Exception as error:
                check(False, f'{test.__name__} broke off', repr(error))
    test_nothing_told()


if __name__ == '__main__':
    main()
    print('ADMIN FAILED: ' + ', '.join(base.failures) if base.failures else 'ADMIN OK')
    sys.exit(1 if base.failures else 0)
