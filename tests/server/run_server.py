"""lumiserver itself: the real program on a free port, over the network. Run: python -I tests/server/run_server.py

Builds lumiserver, the tests' service packages, the program with the services linked in and the client, then checks
what the server promises. The contract without a network is tests/server/contract (lumi tests). Last line: SERVER OK."""

import base64
import ctypes
from concurrent.futures import ThreadPoolExecutor
import hashlib
import hmac
import http.client
import http.server
import json
import os
from pathlib import Path
import shutil
import signal
import socket
import sqlite3
import struct
import subprocess
import sys
import threading
import time

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
OUT = ROOT / 'out' / 'tests' / 'server'
WORK = OUT / 'run'
SERVER = ROOT / 'bin' / 'lumiserver.exe'
STATIC = OUT / 'static' / 'StaticServer.exe'
CLIENT = OUT / 'client' / 'ServerClient.exe'
SIGNING_SECRET = 'signing-secret-of-the-server-tests-0123456789'
PLAIN_PASSWORD = 'plain-password-of-the-tests'
ENVIRONMENT = dict(os.environ, SERVER_TEST_SECRET=SIGNING_SECRET)
ENVIRONMENT['PATH'] = os.pathsep.join([str(ROOT / 'bin'), str(ROOT / 'third_party' / 'win64'), os.environ['PATH']])
TABLE = ('create table customers (id integer primary key, name text not null, phone text not null, '
         'email text not null, row_version integer not null)')
# two keys of a login that is only this test's, as (modulus, private exponent)
KEYS = [(int(
    'a22f049ccd19bb27393361fede4dbfcac23351b8043345c0ed9323144ffd4f2c7e9abf3cdabd27e2ece06f07acab82b3f7cc'
    'd2f5e69c2d4fe7026dbfcd78d347fa0e75b35d10ddfa5cf32991e56caffdf863a55fbef03dcd0f404e4b876e7df926f69fb6'
    '35e68391dbffb162a2e56316a3ed54ff7c5da4f20e6390f4ff1208a913fe62c05621ba529f0d430e546d5fe9742b43a541fb'
    '50236d33bdfd6da50daa611ce042c0c6d2c1e770c1e0a02fd1dfefda77b775c906f3018e7a089a05f9ebc854d0bbc9f4fd2f'
    'bb7d339d83b85c3d1cd49ccb5b1bc72b8c909ef3fc772f0bf226f1f4bd18412bc160106f8c94fb7d883e86cf6adb9487d54c'
    '417b40e7344d', 16), int(
    '61095a54a4796f38d5726607cc66a1b72476d27d3fc96da31daa1e919320b9fa1692c45a21e6e53cafb101331190871513b7'
    '16a7be36711b20e3ca953c29adfc112f6637298abcb1cd24403fc48fb4ea933dba081bb8d922e53055fb94a9ebf4068b6a95'
    'b5387728e4edf94ebf0047695ef7408e969bfd4064cf3cf55d04ca24fdbe6cb7af5d823e4dc215d48aa0a4c9ef8975451bbe'
    '12e4b12b4d9c569eb0e5be1c18d8bde872fc3ae89e22262c65ab016b12fed848e1457f0396fdbacb775c39b9b4f7ab37d4a7'
    '1a2b47ea59479950007489ae7b3e8ab21eafe4ed3ba6b9ffa506959e91bb773b2de774d546a092ee6c7ed772afebf087fd67'
    '35ad95d999', 16)),
        (int(
    'b81bf1e1c21f94aca8611acadf221bef8af9ae8af25057379a2b89e42e51957516560c93790cefbfcee04ab4ef5632855198'
    'ed4595da9d5bdcab935e9b177133c005c82661ab9cbed9919902bdf321b0e768311a196110cb380833088611d9ae036fc4fb'
    '999389ed334d29fc91f0f40b819f16e73278d7df9b642afc71ba8042b9da36f44aa1921d26526942d49d4c7249f3bbcbe2e2'
    '497ea380a47d69c5629d77f330ab190f98379b8706ed465a0530a8536ac31183c705fbc8b0a819d1c869f34958b87a217aae'
    '7eb5e2633080637d0139023c5186d3679503b101a22445b45c9fdc295a4d6b49e2e44a0e33ec8c97571b920a2bc3bb616561'
    'de734da5352d', 16), int(
    '24a5346ff8df14e8ad7fb8ca11bfc3b8da45417f7d6dfbc9a0df4e39da877975e4c31be6da0f0920548642a197d42e1a1fc5'
    'fc18db5d4a82b2ebeaa27e9c40776ec36eb59076b13e9ddd63f99c50c641ada92d2f1dd98429a5c8e9baef74a2af503b3a73'
    '3e7c01b13bcbb4b205acc02fca1f6731eb40c25bb8c24be781326e0715bb0e8b1106446d02040ce4aca670db75a7f0de2520'
    '328548a018473ccc8f76fb06b51f7ffd7e1a9e682fd9275e88f4ddb5c98562b8522f6ebdfa35b9c2e332cad953117b5c355a'
    'aa79ee272321d3d09fd69f29c0b8b659f82483ce8df9c9c1f3fc9316a6ff4f7b27449d28ac9e5784bc23ae1390020f91d6d1'
    '56ff0514be1', 16))]
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def build(folder):
    run = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'build', str(folder)], capture_output=True, timeout=600)
    text = run.stdout.decode('utf-8', 'replace')
    return folder, run.returncode == 0, text[-1500:]


def encode(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode()


def token(roles=('sales',), secret=SIGNING_SECRET, algorithm='HS256', **claims):
    payload = {'sub': 'kim', 'roles': list(roles), 'iss': 'erp', 'aud': 'erp-api', 'exp': int(time.time()) + 600}
    payload.update(claims)
    signed = encode(json.dumps({'alg': algorithm}).encode()) + '.' + encode(json.dumps(payload).encode())
    return signed + '.' + encode(hmac.new(secret.encode(), signed.encode(), hashlib.sha256).digest())


def key_token(key, kid):
    """signed RS256 (PKCS #1 v1.5) with a key of KEYS"""
    modulus, exponent = KEYS[key]
    payload = {'sub': 'kim', 'roles': ['sales'], 'iss': 'erp', 'aud': 'erp-api', 'exp': int(time.time()) + 600}
    signed = encode(json.dumps({'alg': 'RS256', 'kid': kid}).encode()) + '.' + encode(json.dumps(payload).encode())
    digest = bytes.fromhex('3031300d060960864801650304020105000420') + hashlib.sha256(signed.encode()).digest()
    block = b'\0\1' + b'\xff' * (256 - 3 - len(digest)) + b'\0' + digest
    return signed + '.' + encode(pow(int.from_bytes(block, 'big'), exponent, modulus).to_bytes(256, 'big'))


class KeyServer:
    """the key server of a login: down until keys is set"""

    def __init__(self):
        self.keys = []
        owner = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                body = json.dumps({'keys': [{'kty': 'RSA', 'use': 'sig', 'alg': 'RS256', 'kid': f'key-{key}', 'e': 'AQAB',
                                             'n': encode(KEYS[key][0].to_bytes(256, 'big'))} for key in owner.keys]}).encode()
                self.send_response(200 if owner.keys else 503)
                self.send_header('Content-Length', str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, *arguments):
                pass

        self.server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.url = f'http://127.0.0.1:{self.server.server_port}/jwks'


def wait_for(question, seconds=12):
    end = time.time() + seconds
    while time.time() < end:
        if question():
            return True
        time.sleep(0.2)
    return False


class Server:
    """a server process of this test's own; only it is ever stopped"""

    def __init__(self, name, program=SERVER, package='customers.fpl', limits=None, databases=None, settings=None, auth=None,
                 mode='run', services_folder=None, openapi=None, installation=None):
        self.folder = WORK / name
        self.folder.mkdir(parents=True)
        self.database = self.folder / 'erp.db'
        with sqlite3.connect(self.database) as connection:
            connection.execute(TABLE)
            connection.executemany('insert into customers (name, phone, email, row_version) values (?, ?, ?, 1)',
                                   [(f'customer {i}', '', '') for i in range(1, 6)])
        connection.close()
        services = {'customers': {'package': package}, 'trouble': {'package': package, 'settings': settings or
                                                                   {'Greeting': 'hello', 'ApiPassword': 'env:SERVER_TEST_SECRET'}}}
        if program == STATIC:
            for service in services.values():
                del service['package']
        config = {'listen': {'port': 0}, 'databases': databases or {'main': {'uri': str(self.database), 'maxPool': 4}},
                  'auth': dict(auth or {'secret': 'env:SERVER_TEST_SECRET'}, issuer='erp', audience='erp-api'),
                  'log': {'folder': 'log'}, 'limits': limits or {}, 'services': services}
        if openapi:
            config['openapi'] = openapi
        self.config = self.folder / 'server.json'
        self.config.write_text(json.dumps(config), encoding='utf-8')
        command = [str(program), str(self.config)] if program == STATIC else \
            [str(program), mode, str(self.config), *(['--installation', str(installation)] if installation else
                                                     ['--services', str(services_folder or OUT / 'service')])]
        self.output = self.folder / 'output.txt'
        with open(self.output, 'wb') as output:
            self.process = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT, env=ENVIRONMENT,
                                            cwd=self.folder, creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
        self.port = self.wait_for_port()

    def wait_for_port(self):
        end = time.time() + 20
        while time.time() < end:
            for line in self.text().splitlines():
                if 'listening on 127.0.0.1:' in line:
                    return int(line.rsplit(':', 1)[1])
            if self.process.poll() is not None:
                break
            time.sleep(0.02)
        raise RuntimeError('the server did not start: ' + self.text())

    def text(self):
        return self.output.read_bytes().decode('utf-8', 'replace')

    def call(self, method, path, body=None, headers=None, roles=('sales',), bearer=None, timeout=20):
        headers = dict(headers or {})
        if bearer or roles is not None:
            headers.setdefault('Authorization', 'Bearer ' + (bearer or token(roles)))
        if isinstance(body, dict):
            body = json.dumps(body).encode()
        if body is not None:
            headers.setdefault('Content-Type', 'application/json')
        connection = http.client.HTTPConnection('127.0.0.1', self.port, timeout=timeout)
        try:
            connection.request(method, path, body, headers)
            answer = connection.getresponse()
            text = answer.read().decode('utf-8')
            return answer.status, json.loads(text) if text else None, answer
        finally:
            connection.close()

    def ask_to_stop(self):
        self.process.send_signal(signal.CTRL_BREAK_EVENT)

    def stop(self):
        if self.process.poll() is None:
            self.ask_to_stop()
            try:
                self.process.wait(20)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait()
        return self.process.returncode


def test_customers(name, program):
    server = Server(name, program)
    try:
        status, page, _ = server.call('GET', '/customers')
        check(status == 200 and len(page['Items']) == 5, f'{name}: list', f'{status} {page}')
        status, added, answer = server.call('POST', '/customers', {'Name': '한빛상사'})
        check(status == 201 and added == {'Id': 6, 'Name': '한빛상사', 'Phone': '', 'Email': '', 'RowVersion': 1},
              f'{name}: add', f'{status} {added}')
        check(answer.getheader('Content-Type') == 'application/json; charset=utf-8', f'{name}: content type',
              answer.getheader('Content-Type'))
        status, changed, _ = server.call('PUT', '/customers/6', {'Name': '한빛', 'RowVersion': 1})
        check(status == 200 and changed['RowVersion'] == 2, f'{name}: change', f'{status} {changed}')
        cases = [('empty body', 400, 'POST', '/customers', b'', {}), ('broken JSON', 400, 'POST', '/customers', b'{"Name":', {}),
                 ('wrong content type', 415, 'POST', '/customers', b'Name=a', {'Content-Type': 'text/plain'}),
                 ('a form', 415, 'POST', '/customers', b'Name=a', {'Content-Type': 'application/x-www-form-urlencoded'}),
                 ('a form with files', 415, 'POST', '/customers',
                  b'--b\r\nContent-Disposition: form-data; name="a"\r\n\r\n1\r\n--b--\r\n',
                  {'Content-Type': 'multipart/form-data; boundary=b'}),
                 ('not valid', 400, 'POST', '/customers', b'{"Name":""}', {}), ('missing row', 404, 'GET', '/customers/99', None, {}),
                 ('old version', 409, 'PUT', '/customers/6', b'{"Name":"x","RowVersion":1}', {}),
                 ('unknown address', 404, 'GET', '/nothing', None, {}), ('wrong method', 405, 'PATCH', '/customers', b'{}', {})]
        for what, expected, method, path, body, headers in cases:
            status, problem, answer = server.call(method, path, body, headers)
            check(status == expected and answer.getheader('Content-Type', '').startswith('application/problem+json')
                  and problem['status'] == expected and problem['requestId'] == answer.getheader('X-Request-Id'),
                  f'{name}: {what} is {expected}', f'{status} {problem}')
        test_tokens(name, server)
    finally:
        code = server.stop()
    check(code == 0, f'{name}: stops with 0', str(code))


def test_tokens(name, server):
    expired = token(exp=int(time.time()) - 3600)
    unsigned = encode(b'{"alg":"none"}') + '.' + token().split('.')[1] + '.'
    for what, bearer in [('expired', expired), ('of another signer', token(secret='x' * 40)), ('unsigned', unsigned),
                         ('of another issuer', token(iss='other')), ('for another program', token(aud='other')),
                         ('without a name', token(sub='')), ('that is none', 'abc')]:
        status, _, _ = server.call('GET', '/customers', bearer=bearer)
        check(status == 401, f'{name}: a token {what} is 401', str(status))
    status, _, answer = server.call('GET', '/customers', roles=None)
    check(status == 401 and answer.getheader('WWW-Authenticate') == 'Bearer', f'{name}: no token is 401', str(status))
    status, _, _ = server.call('GET', '/customers', roles=['stock'])
    check(status == 403, f'{name}: no role is 403', str(status))
    status, _, _ = server.call('GET', '/customers', bearer=token(aud=['x', 'erp-api']))
    check(status == 200, f'{name}: one of several audiences', str(status))


def test_keys():
    login = KeyServer()
    server = Server('keys', auth={'jwks': login.url})
    try:
        ready = lambda: server.call('GET', '/health/ready', roles=None)[0]
        status = lambda bearer: server.call('GET', '/customers', bearer=bearer)[0]
        check(ready() == 503 and status(key_token(0, 'key-0')) == 401, 'keys: not ready before the login is up')
        login.keys = [0]
        check(wait_for(lambda: ready() == 200), 'keys: ready once the keys came')
        check(status(key_token(0, 'key-0')) == 200, 'keys: a token of the login')
        check(status(key_token(1, 'key-0')) == 401, 'keys: another key under its name is 401')
        check(status(token()) == 401, 'keys: a shared secret is no way in')
        login.keys = [0, 1]
        check(wait_for(lambda: status(key_token(1, 'key-1')) == 200), 'keys: a new key of the login is found')
    finally:
        server.stop()
        login.server.shutdown()


def test_dataset():
    server = Server('dataset')
    try:
        run = subprocess.run([str(CLIENT), f'http://127.0.0.1:{server.port}', token()], capture_output=True, timeout=60,
                             env=ENVIRONMENT)
        text = run.stdout.decode('utf-8', 'replace').strip()
        check(run.returncode == 0 and text.endswith('CLIENT OK'), 'dataset: TRestDataSet reads, changes and adds', text)
    finally:
        server.stop()


def test_large_body():
    server = Server('large', limits={'bodyBytes': 1000})
    try:
        status, problem, answer = server.call('POST', '/customers', b'{"Name":"' + b'x' * 2000 + b'"}')
        check(status == 413 and problem['status'] == 413 and answer.getheader('X-Request-Id'),
              'large: a body over the limit is 413', f'{status} {problem}')
        status, _, _ = server.call('GET', '/customers')
        check(status == 200, 'large: the next request is served', str(status))
    finally:
        server.stop()


def test_busy():
    server = Server('busy')
    try:
        with ThreadPoolExecutor(60) as pool:
            slow = [pool.submit(server.call, 'GET', '/trouble/sleep/3000') for _ in range(48)]
            time.sleep(1.2)
            started = time.time()
            refused, problem, answer = server.call('GET', '/trouble/greet')
            live, _, _ = server.call('GET', '/health/live')
            ready, _, _ = server.call('GET', '/health/ready')
            elapsed = time.time() - started
            statuses = [call.result()[0] for call in slow]
        check(refused == 503 and answer.getheader('Retry-After'), 'busy: the 49th is 503', f'{refused} {problem}')
        check(live == 200 and ready == 200 and elapsed < 1, 'busy: the health addresses answer at once',
              f'{live} {ready} {elapsed:.2f}s')
        check(statuses == [200] * 48, 'busy: the 48 are served', str(statuses))
        status, _, _ = server.call('GET', '/trouble/greet')
        check(status == 200, 'busy: served again afterwards', str(status))
    finally:
        server.stop()


def test_drain():
    server = Server('drain')
    try:
        kept = http.client.HTTPConnection('127.0.0.1', server.port, timeout=10)
        kept.request('GET', '/health/ready')
        first = kept.getresponse()
        first.read()
        with ThreadPoolExecutor(2) as pool:
            slow = pool.submit(server.call, 'GET', '/trouble/sleep/1500')
            time.sleep(0.4)
            server.ask_to_stop()
            time.sleep(0.4)
            kept.request('GET', '/health/ready')
            answer = kept.getresponse()
            answer.read()
            check(first.status == 200 and answer.status == 503, 'drain: ready before, 503 while stopping',
                  f'{first.status} {answer.status}')
            try:
                socket.create_connection(('127.0.0.1', server.port), 3).close()
                refused = False
            except OSError:
                refused = True
            check(refused, 'drain: no new connection')
            status, body, _ = slow.result()
            check(status == 200 and body == {'Text': 'slept'}, 'drain: the request under way is answered', f'{status} {body}')
        kept.close()
        code = server.process.wait(10)
        check(code == 0, 'drain: ends with 0', str(code))
    finally:
        server.stop()
    cut = Server('cutoff', limits={'drainSeconds': 1})
    try:
        with ThreadPoolExecutor(1) as pool:
            slow = pool.submit(cut.call, 'GET', '/trouble/sleep/8000')
            time.sleep(0.4)
            started = time.time()
            cut.ask_to_stop()
            code = cut.process.wait(6)
            check(code == 2 and time.time() - started < 4, 'drain: past drainSeconds it ends with 2', str(code))
            check(slow.exception() is not None, 'drain: that request is cut off')
    finally:
        cut.stop()


def test_failures():
    server = Server('failures')
    try:
        statuses = [server.call('GET', '/trouble/raise')[0] for _ in range(12)]
        check(statuses == [500] * 12, 'failures: an exception in a transaction is 500, twelve times on four connections',
              str(statuses))
        statuses = [server.call('GET', '/trouble/leave')[0] for _ in range(12)]
        check(statuses == [200] * 12, 'failures: a transaction left open', str(statuses))
        status, page, _ = server.call('GET', '/customers')
        names = [row['Name'] for row in page['Items']]
        check(len(names) == 5, 'failures: nothing of either is stored', str(names))
        status, _, _ = server.call('POST', '/customers', {'Name': 'after'})
        check(status == 201, 'failures: the database takes writes again', str(status))

        status, problem, answer = server.call('GET', '/trouble/secret')
        number = answer.getheader('X-Request-Id')
        check(status == 500 and problem == {'type': 'about:blank', 'title': 'Internal Server Error', 'status': 500,
                                            'requestId': number}, 'failures: a 500 says the number only', str(problem))
        bearer = token()
        server.call('GET', '/customers?token=in-the-address', bearer=bearer)
    finally:
        server.stop()
    logs = server.text() + ''.join(path.read_text(encoding='utf-8') for path in (server.folder / 'log').glob('*.log'))
    check(logs.count(number) >= 4 and 'sign-in with *** failed' in logs, 'secrets: the log has the failure, masked')
    check(SIGNING_SECRET not in logs and bearer not in logs and 'in-the-address' not in logs,
          'secrets: no password and no token in the log')


def run_check(name, config, services=None, as_json=True, options=()):
    folder = WORK / name
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / 'server.json'
    path.write_text(json.dumps(config), encoding='utf-8')
    command = [str(SERVER), 'check', str(path), '--services', str(services or OUT / 'service'), *options] + ['--json'] * as_json
    run = subprocess.run(command, capture_output=True, timeout=60, env=ENVIRONMENT, cwd=folder)
    text = run.stdout.decode('utf-8', 'replace')
    return run.returncode, json.loads(text) if as_json else text


SETTINGS = {'Greeting': 'a', 'ApiPassword': 'env:SERVER_TEST_SECRET'}


def test_check():
    config = {'databases': {'main': {'uri': 'erp.db', 'password': PLAIN_PASSWORD}},
              'services': {'customers': {'package': 'customers.fpl'}, 'trouble': {'package': 'customers.fpl', 'settings': SETTINGS}}}
    code, report = run_check('check', config)
    routes = {(route['method'], route['path']): route for service in report['services'] for route in service['routes']}
    added = routes.get(('POST', '/customers'), {})
    check(code == 0 and report['ok'] and len(routes) == 10, 'check: in order, ten routes', str(report)[:600])
    check(added.get('input') == 'TCustomerInput' and added.get('answer') == 'TCustomer' and added.get('roles') == ['sales'] and
          added.get('anonymous') is False, 'check: a route with its types and roles', str(added))
    check(routes.get(('DELETE', '/customers/:id'), {}).get('roles') == ['sales', 'manager'], 'check: both roles')
    check(any('databases.main.password' in warning for warning in report['warnings']), 'check: a password in the file is told',
          str(report['warnings']))
    code, text = run_check('check', config, as_json=False)
    check(code == 0 and 'check: ok' in text and PLAIN_PASSWORD not in text + json.dumps(report) and
          SIGNING_SECRET not in text + json.dumps(report), 'check: shows no secret', text)
    config['databases']['main']['maxPol'] = 3
    code, report = run_check('check', config)
    check(code == 1 and 'databases.main.maxPol' in report['errors'][0], 'check: an unknown key', str(report))


def test_openapi():
    server = Server('openapi', openapi={'serve': True, 'title': 'ERP'})
    try:
        status, document, answer = server.call('GET', '/openapi.json', roles=None)
        check(status == 200 and document['info']['title'] == 'ERP' and '/customers/{id}' in document['paths'] and
              answer.getheader('Content-Type', '').startswith('application/json'), 'openapi: served without a token', str(document)[:300])
        text = json.dumps(document)
        check(SIGNING_SECRET not in text and str(server.database) not in text, 'openapi: tells nothing of the configuration')
        check(server.call('POST', '/openapi.json', {}, roles=None)[0] in (404, 405), 'openapi: only read')
    finally:
        server.stop()
    server = Server('openapi-hidden')
    try:
        check(server.call('GET', '/openapi.json', roles=None)[0] == 404, 'openapi: hidden unless asked for')
    finally:
        server.stop()
    path = WORK / 'openapi' / 'described.json'
    run = subprocess.run([str(SERVER), 'describe', str(OUT / 'service' / 'customers.fpl'), '--openapi', str(path)], capture_output=True,
                         timeout=60, env=ENVIRONMENT)
    check(run.returncode == 0 and json.loads(path.read_text(encoding='utf-8-sig'))['paths'].keys() == document['paths'].keys(),
          'openapi: describe writes the same routes', run.stdout.decode('utf-8', 'replace'))


def service_of(report, name):
    return next((service for service in report['services'] if service['name'] == name), {})


def test_shapes():
    """what the administration makes its forms of: the settings, the databases, a service switched off"""
    services = {'customers': {'package': 'customers.fpl'}, 'trouble': {'package': 'customers.fpl', 'settings': SETTINGS}}
    code, report = run_check('shapes', {'databases': {'main': {'uri': 'erp.db'}}, 'services': services})
    trouble = service_of(report, 'trouble')
    fields = [{'name': 'Greeting', 'type': 'text', 'required': True, 'maxLength': 20},
              {'name': 'ApiPassword', 'type': 'text', 'secret': True}, {'name': 'Tries', 'type': 'integer', 'min': 1, 'max': 9},
              {'name': 'Mood', 'type': 'choice', 'choices': ['mdCalm', 'mdLoud']},
              {'name': 'Hosts', 'type': 'array', 'items': {'type': 'object', 'fields': [
                  {'name': 'Address', 'type': 'text', 'required': True}, {'name': 'Since', 'type': 'date'}]}}]
    check(code == 0 and trouble.get('settings') == fields, 'shapes: the settings of a service', str(trouble.get('settings')))
    check('settings' not in service_of(report, 'customers'), 'shapes: a service without settings')
    check(trouble.get('databases') == ['main'], 'shapes: the database it says it uses', str(trouble.get('databases')))
    code, report = run_check('shapes', {'services': {'trouble': services['trouble']}})
    check(code == 1 and 'uses the database "main"' in report['errors'][0], 'shapes: that one is missing', str(report['errors']))
    # not loaded, so not looked at: neither its settings nor its database
    services['trouble'] = {'package': 'customers.fpl', 'enabled': False, 'settings': {'Wrong': 1}}
    code, report = run_check('shapes', {'services': services})
    check(code == 0 and report['disabled'] == ['trouble'] and [s['name'] for s in report['services']] == ['customers'] and
          'trouble' not in str(report['warnings']), 'shapes: a service switched off', str(report)[:400])

    package = WORK / 'incoming' / 'customers.fpl'
    package.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(OUT / 'service' / 'customers.fpl', package)

    def describe(path):
        run = subprocess.run([str(SERVER), 'describe', str(path), '--json'], capture_output=True, timeout=60, env=ENVIRONMENT)
        return run.returncode, json.loads(run.stdout.decode('utf-8', 'replace'))

    code, report = describe(package)
    check(code == 0 and service_of(report, 'trouble').get('settings') == fields and
          len(service_of(report, 'customers').get('routes', [])) == 5, 'describe: a package without a configuration', str(report)[:600])
    code, report = describe(OUT / 'service' / 'nothing.fpl')
    check(code == 1 and 'nothing.fpl' in report['errors'][0], 'describe: a package that is not there', str(report))


def test_databases():
    config = {'databases': {'main': {'uri': 'there.db'}, 'new': {'uri': 'new.db'},
                            'down': {'uri': 'postgresql://kim:' + PLAIN_PASSWORD + '@127.0.0.1:1/erp'}},
              'services': {'customers': {'package': 'customers.fpl'}}}
    folder = WORK / 'databases'
    folder.mkdir(parents=True)
    sqlite3.connect(folder / 'there.db').close()
    (folder / 'there.db').touch()
    code, report = run_check('databases', config)
    check(code == 0 and 'databases' not in report, 'databases: check alone does not reach for them', str(report)[:400])
    code, report = run_check('databases', config, options=['--databases'])
    found = {entry['name']: entry for entry in report.get('databases', [])}
    check(code == 1 and found['main']['ok'] and found['main']['version'].startswith('3.') and found['main']['kind'] == 'sqlite',
          'databases: one that answers, with its version', str(found))
    check(found['new']['ok'] and found['new']['note'] and not (folder / 'new.db').exists(), 'databases: a new file is told, not made',
          str(found['new']))
    check(not found['down']['ok'] and found['down']['error'] and report['errors'] == ['databases.down: does not answer'] and
          PLAIN_PASSWORD not in json.dumps(report), 'databases: one that is down', str(report['errors']))


def protect(text):
    """CryptProtectData with the machine's key, as the server's administration writes a secret"""
    class Blob(ctypes.Structure):
        _fields_ = [('size', ctypes.c_uint32), ('data', ctypes.c_void_p)]
    data = text.encode()
    source, target = Blob(len(data), ctypes.cast(ctypes.c_char_p(data), ctypes.c_void_p)), Blob()
    assert ctypes.windll.crypt32.CryptProtectData(ctypes.byref(source), None, None, None, None, 5, ctypes.byref(target))
    return ctypes.string_at(target.data, target.size)


def test_protected_secrets():
    secrets = WORK / 'protected' / 'secrets'
    secrets.mkdir(parents=True)
    (secrets / 'signing').write_bytes(protect('protected-' + SIGNING_SECRET))
    (secrets / 'other-machine').write_bytes(b'nothing Windows can decrypt')

    def errors(name):
        config = {'auth': {'secret': 'dpapi:' + name, 'issuer': 'a', 'audience': 'b'},
                  'services': {'customers': {'package': 'customers.fpl'}}}
        code, report = run_check('protected', config)
        return report['errors']

    check(errors('signing') == [], 'secrets: one Windows keeps', str(errors('signing')))
    for name, expected in [('missing', 'the secret missing is not in'), ('other-machine', 'cannot be read on this machine'),
                           ('../server', 'is no name of a secret')]:
        found = errors(name)
        check(len(found) == 1 and expected in found[0], f'secrets: {name} is told', str(found))


def stamp_of(data):
    size = struct.unpack('<I', data[-12:-8])[0]
    assert data[-8:] == b'LUMIABI1'
    return data[:-12 - size], data[-12 - size:-12]


def test_packages():
    """each is refused before anything of it runs: the log of loading would be the service's own initialization"""
    services = WORK / 'services'
    services.mkdir(parents=True)
    good = (OUT / 'service' / 'customers.fpl').read_bytes()
    image, stamp = stamp_of(good)
    (services / 'customers.fpl').write_bytes(good)
    (services / 'nostamp.fpl').write_bytes(image)
    lines = stamp.decode().split('\r\n')
    place = next(i for i, line in enumerate(lines) if line.startswith('server='))
    lines[place] = 'server=' + '0' * (len(lines[place]) - 7)
    other = '\r\n'.join(lines).encode()
    (services / 'otherbase.fpl').write_bytes(image + other + struct.pack('<I', len(other)) + b'LUMIABI1')
    shutil.copy(OUT / 'duplicate' / 'duplicate.fpl', services / 'duplicate.fpl')
    (WORK / 'outside.fpl').write_bytes(good)

    def refused(name, package, expected):
        code, report = run_check('refuse-' + name, {'services': {'customers': {'package': package}}}, services)
        check(code == 1 and len(report['errors']) == 1 and expected in report['errors'][0] and not report['services'],
              f'packages: {name} is refused', str(report))

    refused('no stamp', 'nostamp.fpl', 'no stamp')
    refused('another base', 'otherbase.fpl', 'another version of server')
    refused('a path out', '../outside.fpl', 'without a path')
    refused('a whole path', str(WORK / 'outside.fpl'), 'without a path')
    refused('not there', 'missing.fpl', 'is not in')
    code, report = run_check('refuse-name', {'services': {'customers': {'package': 'customers.fpl'},
                                                          'trouble': {'package': 'duplicate.fpl'}}}, services)
    check(code == 1 and any('"customers" is in customers.fpl and in duplicate.fpl' in error for error in report['errors']),
          'packages: one name twice is refused', str(report))
    run = subprocess.run([str(SERVER), 'run', str(WORK / 'refuse-name' / 'server.json'), '--services', str(services)],
                         capture_output=True, timeout=60, env=ENVIRONMENT)
    text = run.stdout.decode('utf-8', 'replace')
    check(run.returncode == 1 and 'listening' not in text and 'duplicate.fpl' in text, 'packages: run refuses it too', text)


def test_contract_source():
    """a service sees nothing of the network's units"""
    for path in sorted((ROOT / 'source' / 'server').glob('*.pas')):
        interface = path.read_text(encoding='utf-8').split('\nimplementation', 1)[0]
        check('Net.' not in interface.split('\ninterface', 1)[1], f'interface: {path.name} without Net.')


def main():
    if '--no-build' not in sys.argv:
        with ThreadPoolExecutor(5) as pool:
            for folder, ok, text in pool.map(build, [ROOT / 'source' / 'server' / 'host'] +
                                             [HERE / name for name in ('service', 'duplicate', 'static', 'client')]):
                check(ok, f'build: {folder.name}', text)
        if failures:
            return
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    test_contract_source()
    tests = [lambda: test_customers('packages', SERVER), lambda: test_customers('static', STATIC), test_keys, test_dataset,
             test_large_body, test_failures, test_check, test_openapi, test_packages, test_shapes, test_databases, test_protected_secrets]
    with ThreadPoolExecutor(4) as pool:
        for result in [pool.submit(test) for test in tests]:
            try:
                result.result()
            except Exception as error:
                check(False, 'a test broke off', repr(error))
    # what measures time runs alone
    for test in (test_busy, test_drain):
        try:
            test()
        except Exception as error:
            check(False, f'{test.__name__} broke off', repr(error))


if __name__ == '__main__':
    main()
    print('SERVER FAILED: ' + ', '.join(failures) if failures else 'SERVER OK')
    sys.exit(1 if failures else 0)
