"""lumiserver supervise: one worker follows another while clients ask, and none of them notices.
Run: python -I tests/server/run_exchange.py [--no-build]

Last line: EXCHANGE OK."""

from concurrent.futures import ThreadPoolExecutor
import http.client
import json
from pathlib import Path
import shutil
import socket
import sys
import threading
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_server as base
import run_supervisor as supervisor
from run_server import check, wait_for

WORK = base.WORK = supervisor.WORK = base.OUT / 'exchange'
EXCHANGES = 8


class Load:
    """clients that ask all the time: half of them with a connection for each request, half keep theirs"""

    def __init__(self, server, clients=12):
        self.server, self.answers, self.faults, self.guard, self.over = server, 0, [], threading.Lock(), False
        self.threads = [threading.Thread(target=self.ask, args=(i % 2 == 1,)) for i in range(clients)]
        self.headers = {'Authorization': 'Bearer ' + base.token()}

    def ask(self, keeps):
        connection = None
        while not self.over:
            try:
                connection = connection or http.client.HTTPConnection('127.0.0.1', self.server.port, timeout=15)
                connection.request('GET', '/customers', headers=self.headers)
                answer = connection.getresponse()
                answer.read()
                fault = '' if answer.status == 200 else str(answer.status)
            except Exception as error:
                fault = ('kept: ' if keeps else 'new: ') + repr(error)
                connection.close()
            with self.guard:
                self.answers += not fault
                if fault:
                    self.faults.append(fault)
            if not keeps:
                connection.close()
                connection = None
            # a new connection each time leaves one behind for minutes: this machine has 16,000
            time.sleep(0.01 if keeps else 0.04)

    def __enter__(self):
        for thread in self.threads:
            thread.start()
        return self

    def __exit__(self, *_):
        self.over = True
        for thread in self.threads:
            thread.join()


def exchange(server):
    """asks for one and waits until it is over; the fault"""
    number = server.ask('exchange')['exchange']
    found = {}

    def over():
        found.update(server.ask('status').get('exchange', {}))
        return found.get('number') == number and found['over']
    assert wait_for(over, 40), server.text()
    return found['error']


def set_listen(server, **listen):
    config = json.loads(server.config.read_text(encoding='utf-8'))
    config['listen'] = listen
    server.config.write_text(json.dumps(config), encoding='utf-8')


def free_port():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        return probe.getsockname()[1]


def test_load():
    server = supervisor.Supervised('load', limits={'drainSeconds': 8})
    try:
        workers = [server.wait_for_worker()]
        with Load(server) as load:
            for _ in range(EXCHANGES):
                time.sleep(0.5)
                fault = exchange(server)
                assert not fault, fault
                workers.append(server.worker()['processId'])
            time.sleep(0.5)
        check(not load.faults and load.answers > 1000, f'load: {EXCHANGES} exchanges, {load.answers} requests, none failed',
              f'{len(load.faults)}: {load.faults[:3]}')
        check(len(set(workers)) == EXCHANGES + 1 and server.ask('status')['restarts'] == 0, 'load: a new worker each time', str(workers))
        check(wait_for(lambda: not any(map(supervisor.is_running, workers[:-1])), 20) and supervisor.is_running(workers[-1]),
              'load: the old ones are gone')
        log = ''.join(path.read_text(encoding='utf-8') for path in (server.folder / 'log').glob('server-*.log'))
        check(log.count('/customers 200 ') == load.answers, 'load: every request is in the log of both',
              f'{log.count("/customers 200 ")} of {load.answers}')
        check('by force' not in server.text(), 'load: none had to be ended by force')
    finally:
        check(server.stop() == 0, 'load: ends with 0')


def test_connections():
    server = supervisor.Supervised('connections', limits={'drainSeconds': 8})
    try:
        first = server.wait_for_worker()
        bearer = {'Authorization': 'Bearer ' + base.token()}
        kept, idle = [http.client.HTTPConnection('127.0.0.1', server.port, timeout=20) for _ in range(2)]
        for connection in (kept, idle):
            connection.request('GET', '/customers', headers=bearer)
            connection.getresponse().read()
        with ThreadPoolExecutor(1) as pool:
            slow = pool.submit(server.call, 'GET', '/trouble/sleep/6000')
            time.sleep(0.4)
            check(exchange(server) == '' and server.worker()['processId'] != first and not slow.done(),
                  'connections: does not wait for a slow request')
            kept.request('GET', '/customers', headers=bearer)
            answer = kept.getresponse()
            answer.read()
            check(answer.status == 200 and answer.getheader('Connection') == 'close', 'connections: a kept one is answered and closed',
                  f'{answer.status} {answer.getheader("Connection")}')
            status, body, _ = slow.result()
            check(status == 200 and body == {'Text': 'slept'}, 'connections: the slow one is answered', f'{status} {body}')
        idle.sock.settimeout(10)
        check(idle.sock.recv(1) == b'', 'connections: an idle one is closed')
        check(wait_for(lambda: not supervisor.is_running(first)), 'connections: then the old worker ends')
    finally:
        server.stop()


def test_stop_meanwhile():
    server = supervisor.Supervised('stop')
    try:
        first = server.wait_for_worker()
        with ThreadPoolExecutor(1) as pool:
            slow = pool.submit(server.call, 'GET', '/trouble/sleep/4000')
            time.sleep(0.4)
            exchange(server)
            second = server.worker()['processId']
            server.ask('stop')
            check(slow.result()[0] == 200, 'stop: what the retired worker was asked is answered')
        check(wait_for(lambda: server.ask('status')['state'] == 'stopped') and not supervisor.is_running(first) and
              not supervisor.is_running(second), 'stop: both have ended')
        check(not server.ask('exchange')['ok'], 'stop: nothing to exchange then')
        server.ask('start')
        third = server.wait_for_worker()
        server.ask('exchange')
        server.process.kill()
        server.process.wait()
        check(wait_for(lambda: not supervisor.is_running(third)), 'stop: none outlives its supervisor')
    finally:
        server.stop()


def test_faults():
    server = supervisor.Supervised('faults')
    try:
        first = server.wait_for_worker()
        good = server.config.read_text(encoding='utf-8')
        with Load(server) as load:
            for text in ('{"listen": ', good.replace('customers.fpl', 'nowhere.fpl')):
                server.config.write_text(text, encoding='utf-8')
                fault = exchange(server)
                check('ended with 1' in fault and server.worker()['processId'] == first, 'faults: the old worker goes on', fault)
            server.config.write_text(good, encoding='utf-8')
            server.ask('exchange')
            supervisor.kill(first)
            second = server.wait_for_worker(first)
        check(load.answers > 100 and all('new' in fault or 'kept' in fault for fault in load.faults), 'faults: answered meanwhile',
              str(load.faults[:3]))
        check(server.call('GET', '/customers')[0] == 200 and exchange(server) == '' and server.wait_for_worker(second),
              'faults: one that dies during an exchange is followed all the same')
    finally:
        server.stop()


def test_keys():
    """a worker without the keys of the login would refuse everybody: it does not get the connections"""
    login = base.KeyServer()
    login.keys = [0]
    server = supervisor.Supervised('keys', auth={'jwks': login.url})
    try:
        first = server.wait_for_worker()
        login.keys = []
        check('not ready after' in exchange(server) and server.worker()['processId'] == first and
              server.call('GET', '/customers', bearer=base.key_token(0, 'key-0'))[0] == 200, 'keys: the old worker goes on')
        login.keys = [0]
        check(exchange(server) == '' and server.call('GET', '/customers', bearer=base.key_token(0, 'key-0'))[0] == 200,
              'keys: with them it is followed')
    finally:
        server.stop()


def test_address():
    server = supervisor.Supervised('address')
    try:
        server.wait_for_worker()
        old, port = server.port, free_port()
        set_listen(server, port=port)
        check(exchange(server) == '' and server.wait_for_worker() and server.port == port and
              server.call('GET', '/customers')[0] == 200, 'address: another port', server.text()[-500:])

        def refused():
            try:
                socket.create_connection(('127.0.0.1', old), 3).close()
                return False
            except OSError:
                return True
        check(wait_for(refused), 'address: the old one is free')
        set_listen(server, address='0.0.0.0', port=port)
        check(exchange(server) == '' and server.wait_for_worker() and server.call('GET', '/customers')[0] == 200 and
              '0.0.0.0' in server.text(), 'address: another address of the same port', server.text()[-500:])

        with socket.socket() as taken:
            taken.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
            taken.bind(('127.0.0.1', 0))
            taken.listen()
            set_listen(server, port=taken.getsockname()[1])
            check(exchange(server) != '' and server.call('GET', '/customers')[0] == 200 and 'cannot be taken' in server.text(),
                  'address: one that is taken changes nothing')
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
    with ThreadPoolExecutor(6) as pool:
        for test, result in [(test, pool.submit(test)) for test in (test_load, test_connections, test_stop_meanwhile, test_faults, test_keys,
                                                                    test_address)]:
            try:
                result.result()
            except Exception as error:
                check(False, f'{test.__name__} broke off', repr(error))
    if not base.failures:
        def is_gone():
            shutil.rmtree(WORK, ignore_errors=True)
            return not WORK.exists()
        check(wait_for(is_gone, 5), 'no process is left that holds a file', str([str(path) for path in WORK.rglob('*')]))


if __name__ == '__main__':
    main()
    print('EXCHANGE FAILED: ' + ', '.join(base.failures) if base.failures else 'EXCHANGE OK')
    sys.exit(1 if base.failures else 0)
