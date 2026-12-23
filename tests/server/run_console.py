"""The console of a server: who gets in, and an installation from nothing to a served request through its pages' API.
Run: python -I tests/server/run_console.py [--no-build]

The pages themselves are looked at in a browser by console_pages.mjs. Last line: CONSOLE OK."""

from concurrent.futures import ThreadPoolExecutor
import http.client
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
import run_admin as admin
from run_server import check, wait_for

WORK = base.WORK = supervisor.WORK = admin.WORK = base.OUT / 'console'


class Console:
    """an installation under a supervisor of this test's own, and a page that has come in"""

    def __init__(self, name, config=None, console=None, server=base.SERVER, installation=None):
        self.folder = WORK / name
        self.services = self.folder / 'services'
        self.incoming = self.folder / 'incoming'
        for folder in (self.folder / 'config', self.services, self.incoming):
            folder.mkdir(parents=True)
        self.config = self.folder / 'config' / 'server.json'
        if config is not None:
            self.config.write_text(json.dumps(config), encoding='utf-8')
        (self.config.parent / 'console.json').write_text(json.dumps({'port': 0, **(console or {})}), encoding='utf-8')
        self.output = self.folder / 'output.txt'
        with open(self.output, 'wb') as output:
            self.process = subprocess.Popen([str(server), 'supervise', str(self.config), *(['--installation', str(installation)] if installation else ['--services', str(self.services)])],
                                            stdout=output, stderr=subprocess.STDOUT, env=base.ENVIRONMENT, cwd=self.folder,
                                            creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
        self.token = ''

    def text(self):
        return self.output.read_bytes().decode('utf-8', 'replace')

    def control(self, *words, **options):
        return admin.control(self.config, *words, **options)

    def open(self):
        """the key of a new address; sets the port"""
        found = {}

        def given():
            code, answer = self.control('console')
            found.update(answer)
            return code == 0

        assert wait_for(given), f'{found} {self.text()}'
        address, key = found['address'].split('/#')
        self.port = int(address.rsplit(':', 1)[1])
        return key

    def enter(self):
        status, answer, _ = self.call('POST', 'enter', {'key': self.open()}, token='')
        assert status == 200, answer
        self.token = answer['token']
        return self

    def raw(self, method, path, body=None, headers=None):
        connection = http.client.HTTPConnection('127.0.0.1', self.port, timeout=60)
        try:
            connection.putrequest(method, path, skip_host=True)
            headers = {'Host': f'127.0.0.1:{self.port}', **(headers or {})}
            if body is not None:
                headers['Content-Length'] = str(len(body))
            for name, value in headers.items():
                connection.putheader(name, value)
            connection.endheaders(body)
            answer = connection.getresponse()
            return answer.status, answer.read().decode('utf-8'), answer
        finally:
            connection.close()

    def call(self, method, path, body=None, headers=None, token=None):
        token = self.token if token is None else token
        headers = {**({'Authorization': 'Bearer ' + token} if token else {}),
                   **({'Content-Type': 'application/json'} if body is not None else {}), **(headers or {})}
        status, text, answer = self.raw(method, '/api/' + path, json.dumps(body).encode() if body is not None else None, headers)
        admin.outputs.append(text if 'enter' not in path else '')
        return status, json.loads(text) if text else {}, answer

    def get(self, path):
        status, answer, _ = self.call('GET', path)
        assert status == 200, (path, status, answer)
        return answer

    def post(self, path, body=None):
        return self.call('POST', path, body or {})[:2]

    def job(self, path, body=None):
        """starts one and gives its report"""
        status, answer = self.post(path, body)
        assert status == 200, (path, status, answer)
        assert wait_for(lambda: not self.get('state')['job']['running'], 60)
        return self.get('state')['job']['report']

    def value(self, path, value):
        return self.post('draft/values', {'values': [{'path': path.split('.'), 'value': value}]})

    def stop(self):
        if self.process.poll() is None:
            self.process.send_signal(base.signal.CTRL_BREAK_EVENT)
            self.process.wait(60)
        return self.process.returncode


def test_door():
    console = Console('door', {})
    try:
        key = console.open()
        here = f'127.0.0.1:{console.port}'
        status, page, answer = console.raw('GET', '/')
        policy = answer.getheader('Content-Security-Policy', '')
        check(status == 200 and '<script src="/console.js"' in page and "default-src 'none'" in policy and
              "frame-ancestors 'none'" in policy and answer.getheader('Set-Cookie') is None, 'door: the page', policy)
        check(all(console.raw('GET', path)[0] == 200 for path in ('/console.css', '/console.js', '/texts.js')), 'door: its files')
        for path in ('state', 'draft', 'log', 'nothing', '../server.json'):
            status, _, _ = console.call('GET', path)
            check(status == 401, f'door: {path} without a token is 401', str(status))
        for path in ('server', 'draft/apply', 'draft/values'):
            check(console.call('POST', path, {'action': 'stop'})[0] == 401, f'door: {path} without a token is 401')
        check(console.raw('GET', '/health/ready')[0] == 401, 'door: no health address either')

        for what, headers in (('another host', {'Host': f'evil.example:{console.port}'}), ('localhost', {'Host': f'localhost:{console.port}'}),
                              ('another site', {'Origin': 'https://evil.example'}), ('another port', {'Origin': 'http://127.0.0.1:1'}),
                              ('no site', {'Origin': 'null'})):
            status = console.raw('POST', '/api/enter', json.dumps({'key': key}).encode(), {'Content-Type': 'application/json', **headers})[0]
            check(status == 403, f'door: from {what} is 403', str(status))
        check(console.raw('POST', '/api/enter', json.dumps({'key': key}).encode(), {'Content-Type': 'text/plain'})[0] == 415,
              'door: JSON only')
        check(console.call('POST', 'enter', {'key': 'x' * 64})[0] == 401, 'door: a key that is none')
        status, answer, _ = console.call('POST', 'enter', {'key': key}, {'Origin': 'http://' + here})
        check(status == 200 and len(answer['token']) == 64, 'door: a key lets in')
        check(console.call('POST', 'enter', {'key': key})[0] == 401, 'door: once')
        console.token = answer['token']
        status, answer, _ = console.call('GET', 'state')
        check(status == 200 and answer['user'] == base.os.environ['USERNAME'], 'door: as who asked for the address', str(answer))
        check(console.call('GET', 'nothing')[0] == 404 and console.call('POST', 'state', {})[0] == 404, 'door: an address that is none')
        check(console.call('POST', 'leave', {})[0] == 204 and console.call('GET', 'state')[0] == 401, 'door: out again')
        check(key not in console.text(), 'door: the key is in no log')
    finally:
        check(console.stop() == 0, 'door: the supervisor ends with 0', console.text())


def test_from_nothing():
    """an empty installation: database, service, start, a request that is a 200 - the pages alone"""
    console = Console('nothing')
    try:
        console.enter()
        with socket.create_server(('127.0.0.1', 0)) as free:
            port = free.getsockname()[1]
        with base.sqlite3.connect(console.folder / 'erp.db') as connection:
            connection.execute(base.TABLE)
        connection.close()
        check(console.get('draft')['changes'] == [], 'nothing: no changes yet')
        console.post('draft/values', {'values': [{'path': ['databases', 'main', 'uri'], 'value': str(console.folder / 'erp.db')},
                                                 {'path': ['databases', 'main', 'maxPool'], 'value': 3}, {'path': ['listen', 'port'], 'value': port},
                                                 {'path': ['auth', 'issuer'], 'value': 'erp'}, {'path': ['auth', 'audience'], 'value': 'erp-api'},
                                                 {'path': ['log', 'folder'], 'value': str(console.folder / 'log')}]})
        status, answer = console.post('draft/secret', {'path': ['auth', 'secret'], 'value': base.SIGNING_SECRET})
        draft = console.get('draft')
        check(status == 200 and draft['config']['auth']['secret'].startswith('dpapi:auth-secret-') and not console.config.exists(),
              'nothing: a draft is not the file yet', str(draft))
        status, report = console.post('draft/check', {'databases': True})
        check(status == 200 and report['result'] == 'checked' and report['databases'][0]['ok'], 'nothing: the database answers', str(report))

        check(console.get('incoming')['files'] == [], 'nothing: no package yet')
        shutil.copy(base.OUT / 'service' / 'customers.fpl', console.incoming)
        check([entry['name'] for entry in console.get('incoming')['files']] == ['customers.fpl'], 'nothing: a new package')
        for name in ('..\\services\\x.fpl', 'c:x.fpl', 'server.json', ''):
            check(console.post('draft/package', {'file': name})[0] == 400, f'nothing: not from elsewhere: {name or "nothing"}')
        status, report = console.post('draft/package', {'file': 'customers.fpl'})
        trouble = next(service for service in report['services'] if service['name'] == 'trouble')
        check(status == 200 and {field['name'] for field in trouble['settings']} >= {'Greeting', 'ApiPassword'} and
              not (console.services / 'customers.fpl').exists(), 'nothing: what is in it', str(report))
        status, report = console.post('draft/check')
        check(report['result'] == 'refused' and 'Greeting' in str(report['errors']), 'nothing: the settings are missing', str(report))
        console.value('services.trouble.settings.Greeting', 'hello')
        console.post('draft/secret', {'path': ['services', 'trouble', 'settings', 'ApiPassword'], 'value': base.PLAIN_PASSWORD})

        report = console.job('draft/apply')
        state = console.get('state')
        check(report['result'] == 'done' and state['server']['state'] == 'running' and state['server']['worker']['port'] == port,
              'nothing: applied and running', str(report))
        server = type('Served', (), {'port': port})()
        call = lambda *words, **options: base.Server.call(server, *words, **options)
        check(call('GET', '/customers')[0] == 200 and call('GET', '/trouble/greet')[1] == {'Text': 'hello'}, 'nothing: it serves')
        draft = console.get('draft')
        check(draft['changes'] == [] and draft['packages'] == [] and list(console.incoming.iterdir()) == [], 'nothing: nothing is left to apply')
        services = console.get('services')
        check(services['running'] and any(route['counts']['requests'] for service in services['services'] for route in service['routes']),
              'nothing: the counts', str(services)[:300])
        check(console.get('databases')['databases'][0]['maxPool'] == 3, 'nothing: the pool')
        check(any('/customers 200' in line for line in console.get('log?text=/customers')['lines']), 'nothing: the log')
        change = console.get('history')['changes'][0]
        check(change['user'] == base.os.environ['USERNAME'] and change['action'] == 'console' and change['result'] == 'done', 'nothing: the record', str(change))

        # one that does not run is taken back; its draft stays to be corrected
        with socket.create_server(('127.0.0.1', 0)) as busy:
            console.value('listen.port', busy.getsockname()[1])
            report = console.job('draft/apply')
        check(report['result'] == 'taken back' and call('GET', '/customers')[0] == 200 and len(console.get('draft')['changes']) == 1,
              'nothing: taken back', str(report))
        check(console.post('rollback')[0] == 409, 'nothing: no rollback over changes')
        console.post('draft/discard')

        console.value('services.trouble.enabled', False)
        check(console.job('draft/apply')['result'] == 'done' and call('GET', '/trouble/greet')[0] == 404, 'nothing: a service turned off')
        check(console.job('rollback')['result'] == 'done' and call('GET', '/trouble/greet')[0] == 200, 'nothing: rollback')
        console.job('server', {'action': 'stop'})
        check(console.get('state')['server']['state'] == 'stopped' and not console.get('services')['running'], 'nothing: stop')
        console.job('server', {'action': 'start'})
        check(call('GET', '/customers')[0] == 200, 'nothing: start')

        # somebody else's change meanwhile
        console.value('databases.main.maxPool', 4)
        check(console.control('db', 'set', 'main', '--max-pool', '5')[0] == 0 and console.get('draft')['outdated'] and
              console.job('draft/apply')['result'] == 'refused', 'nothing: the file was changed elsewhere')
    finally:
        check(console.stop() == 0, 'nothing: the supervisor ends with 0', console.text()[-600:])


def test_secrets():
    """what is written in the file itself does not get to a page, and comes back whole"""
    config = {'databases': {'main': {'uri': f'postgresql://app:{base.PLAIN_PASSWORD}@db/erp'}}, 'auth': {'secret': base.SIGNING_SECRET, 'issuer': 'a', 'audience': 'b'}}
    console = Console('secrets', config)
    now = lambda: console.config.read_text(encoding='utf-8')
    try:
        console.enter()
        shown = console.get('draft')['config']
        check(shown['databases']['main']['uri'] == 'postgresql://app:***@db/erp' and shown['auth']['secret'] == '***', 'secrets: masked', str(shown))
        check(console.value('auth.secret', '***')[0] == 200 and console.get('draft')['changes'] == [], 'secrets: the mask means as it is')
        check(console.value('auth.jwks', 'x***')[0] == 400 and console.value('databases.main.uri', 'postgresql://app:***@other/erp')[0] == 400,
              'secrets: it is no value')
        check(console.value('users.a', 1)[0] == 400, 'secrets: a key the configuration does not have')
        console.value('databases.main', {'uri': 'postgresql://app:***@db/erp', 'maxPool': 2})
        console.job('server', {'action': 'stop'})
        report = console.job('draft/apply')
        check(report['result'] == 'done' and base.PLAIN_PASSWORD in now() and json.loads(now())['databases']['main']['maxPool'] == 2,
              'secrets: one that was masked stays', str(report))
        console.post('draft/hide', {'path': ['databases', 'main', 'uri']})
        console.post('draft/hide', {'path': ['auth', 'secret']})
        main = console.get('draft')['config']['databases']['main']
        check(main['uri'] == 'postgresql://app@db/erp' and main['password'].startswith('dpapi:databases-main-password-'), 'secrets: moved out of the address', str(main))
        report = console.job('draft/apply')
        check(report['result'] == 'done' and base.PLAIN_PASSWORD not in now() and base.SIGNING_SECRET not in now(), 'secrets: and out of the file', str(report))
        console.value('databases.main.uri', f'postgresql://app:{admin.OTHER_SECRET}@db/erp')
        check(admin.OTHER_SECRET not in json.dumps(console.get('draft')), 'secrets: a password that is pasted is kept')
    finally:
        console.stop()
        # the first one had them in it, which is what the test is about
        shutil.rmtree(console.config.parent / 'history', ignore_errors=True)


def test_without():
    """turned off, or with a wrong console.json: the server runs all the same"""
    config = {'listen': {'port': 0}}
    for name, settings in (('off', {'enabled': False}), ('wrong', {'color': 'red'})):
        console = Console(name, config, settings)
        try:
            check(wait_for(lambda: console.control('status')[1].get('state') in ('waiting', 'starting')), f'{name}: the supervisor is there')
            code, answer = console.control('console')
            check(code == 1 and 'no console' in str(answer), f'{name}: no console', str(answer))
            said = lambda: 'there is no console' in console.text()
            check(not said() if name == 'off' else wait_for(said), f'{name}: the log says why', console.text())
        finally:
            console.stop()


def test_no_package():
    """a program without serverconsole.fpl beside it serves, and has no console"""
    alone = WORK / 'alone' / base.SERVER.name
    alone.parent.mkdir()
    # links: they are many
    for file in [base.SERVER, *base.SERVER.parent.glob('*.fpl')]:
        if file.name != 'serverconsole.fpl':
            base.os.link(file, alone.parent / file.name)
    console = Console('package', {'listen': {'port': 0}, 'services': {'notes': {'package': 'notes.fpl', 'settings': {'Title': 'x'}}}}, server=alone)
    shutil.copy(admin.NOTES, console.services)
    try:
        check(wait_for(lambda: console.control('status')[1].get('worker', {}).get('ready')), 'package: the server runs without it', console.text())
        code, answer = console.control('console')
        check(code == 1 and 'no console' in str(answer), 'package: and says that it has no console', str(answer))
    finally:
        console.stop()


def test_ending():
    """the supervisor is told to end in the middle of a change: it is through or taken back, not half"""
    console = Console('ending', {'listen': {'port': 0}, 'log': {'folder': '../log'}})
    shutil.copy(admin.NOTES, console.incoming)
    try:
        console.enter()
        console.post('draft/package', {'file': 'notes.fpl'})
        console.value('services.notes.settings.Title', 'first')
        assert console.job('draft/apply')['result'] == 'done'
        before = console.config.read_bytes()
        console.value('limits.pageRows', 7)
        console.post('draft/apply')
        console.process.send_signal(base.signal.CTRL_BREAK_EVENT)
        start = time.time()
        code = console.process.wait(60)
        after = console.config.read_bytes()
        result = json.loads((console.config.parent / 'changes.jsonl').read_text(encoding='utf-8').splitlines()[-1])
        # stopped before the change had begun: the record is still the one of before
        is_whole = after == before or (json.loads(after)['limits'] == {'pageRows': 7} and result['changed'] == ['limits'] and result['result'] == 'done')
        check(code == 0 and time.time() - start < 20 and is_whole and not Path(str(console.config) + '.lock').exists(),
              'ending: a change is through or taken back', f'{code} {time.time() - start:.1f}s {result}')
    finally:
        console.stop()


def main():
    if '--no-build' not in sys.argv:
        folders = [base.ROOT / 'source' / 'server' / 'host', base.ROOT / 'source' / 'server' / 'ctl', base.HERE / 'service', base.HERE / 'notes']
        with ThreadPoolExecutor(3) as pool:
            for folder, ok, text in pool.map(base.build, folders):
                check(ok, f'build: {folder.name}', text)
        if base.failures:
            return
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    with ThreadPoolExecutor(4) as pool:
        for test, result in [(test, pool.submit(test)) for test in (test_door, test_from_nothing, test_secrets, test_without, test_no_package, test_ending)]:
            try:
                result.result()
            except Exception as error:
                check(False, f'{test.__name__} broke off', repr(error))

    written = [path.read_bytes() for pattern in ('**/changes.jsonl', '**/*.log', '**/output.txt', '**/history/*') for path in WORK.glob(pattern)]
    texts = ''.join(admin.outputs) + b''.join(written).decode('utf-8', 'replace')
    for name, secret in (('password', base.PLAIN_PASSWORD), ('signing secret', base.SIGNING_SECRET), ('other secret', admin.OTHER_SECRET)):
        check(secret not in texts, f'told: the {name} nowhere')


if __name__ == '__main__':
    main()
    print('CONSOLE FAILED: ' + ', '.join(base.failures) if base.failures else 'CONSOLE OK')
    sys.exit(1 if base.failures else 0)
