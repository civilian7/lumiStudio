"""lumiserver supervise: the server in a process of its own, kept running and asked over a pipe.
Run: python -I tests/server/run_supervisor.py [--no-build]

As a service of Windows it is tests/server/service_install.ps1, which needs an administrator. Last line: SUPERVISOR OK."""

from concurrent.futures import ThreadPoolExecutor
import ctypes
from ctypes import wintypes
import hashlib
import json
import msvcrt
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_server as base
from run_server import check, wait_for

WORK = base.WORK = base.OUT / 'supervisor'
LEVEL = base.OUT / 'worker' / 'WorkerLevel.exe'
kernel, advapi = ctypes.WinDLL('kernel32', use_last_error=True), ctypes.WinDLL('advapi32', use_last_error=True)
kernel.OpenProcess.restype = wintypes.HANDLE


def is_running(process):
    handle = kernel.OpenProcess(0x100000, False, process)
    if not handle:
        return False
    running = kernel.WaitForSingleObject(wintypes.HANDLE(handle), 0) != 0
    kernel.CloseHandle(wintypes.HANDLE(handle))
    return running


def kill(process):
    """a worker of this test's own supervisor"""
    subprocess.run(['taskkill', '/f', '/pid', str(process)], capture_output=True)


def label_low(path):
    """a program of the low level may write to it"""
    rights = '(OI)(CI)' if path.is_dir() else ''
    # only full control lets a person change the label of what is theirs
    for options in (['/grant', f'{os.environ["USERNAME"]}:{rights}F'], ['/setintegritylevel', rights + 'L']):
        run = subprocess.run(['icacls', str(path), *options], capture_output=True)
        assert run.returncode == 0, run.stdout


class Supervised(base.Server):
    def __init__(self, name, **options):
        super().__init__(name, mode='supervise', **options)

    @property
    def pipe(self):
        name = hashlib.sha256(str(self.config).upper().encode()).hexdigest()[:24]
        return r'\\.\pipe\lumiserver-' + name

    def ask(self, command, pipe=None):
        for _ in range(50):
            try:
                with open(pipe or self.pipe, 'r+b', buffering=0) as stream:
                    stream.write(json.dumps({'command': command}).encode())
                    text = b''
                    while True:
                        text += stream.read(65536)
                        try:
                            return json.loads(text)
                        except ValueError:
                            continue
            except OSError:
                time.sleep(0.05)
        return {}

    def worker(self):
        return self.ask('status').get('worker', {})

    def wait_for_worker(self, other_than=0):
        """the process number of a worker that serves; its port is this server's from now on"""
        found = {}

        def serves():
            found.update(self.worker())
            return found.get('ready') and found['processId'] != other_than

        assert wait_for(serves), self.text()
        self.port = found['port']
        return found['processId']


def test_restart():
    server = Supervised('restart')
    try:
        first = server.wait_for_worker()
        check(first != server.process.pid and server.call('GET', '/customers')[0] == 200, 'restart: a worker of its own serves')
        kill(first)
        second = server.wait_for_worker(first)
        status = server.ask('status')
        check(server.call('GET', '/customers')[0] == 200 and status['state'] == 'running' and status['restarts'] == 1 and
              status['lastExitCode'] == 1, 'restart: a killed worker is replaced', str(status))
        kill(second)
        third = server.wait_for_worker(second)
        check(server.ask('status')['restarts'] == 2, 'restart: and again')
        server.process.kill()
        server.process.wait()
        check(wait_for(lambda: not is_running(third)), 'restart: the worker does not outlive its supervisor')
    finally:
        server.stop()


def test_commands():
    server = Supervised('commands')
    try:
        first = server.wait_for_worker()
        second = subprocess.run([str(base.SERVER), 'supervise', str(server.config)], capture_output=True, timeout=30,
                                env=base.ENVIRONMENT)
        check(second.returncode == 1 and b'has a supervisor already' in second.stdout, 'commands: one supervisor to a configuration',
              second.stdout.decode('utf-8', 'replace'))
        with ThreadPoolExecutor(1) as pool:
            slow = pool.submit(server.call, 'GET', '/trouble/sleep/1500')
            time.sleep(0.5)
            check(server.worker().get('activeRequests') == 1, 'commands: the requests under way')
            check(server.ask('stop')['ok'], 'commands: stop')
            time.sleep(0.3)
            check(server.ask('status')['state'] == 'stopping', 'commands: says that it is stopping')
            check(slow.result()[0] == 200, 'commands: the request under way is answered')
        check(wait_for(lambda: server.ask('status')['state'] == 'stopped') and not is_running(first), 'commands: stopped')
        check(server.ask('services') == {'ok': False, 'error': 'the server is not running'}, 'commands: nothing to ask then')
        server.ask('start')
        started = server.wait_for_worker()
        server.ask('restart')
        check(server.wait_for_worker(started) != started and server.ask('status')['restarts'] == 0, 'commands: start and restart')
        check(not server.ask('delete')['ok'], 'commands: an unknown one is refused')
    finally:
        code = server.stop()
    check(code == 0, 'commands: Ctrl+Break ends the supervisor with 0', str(code))
    log = ''.join(path.read_text(encoding='utf-8') for path in (server.folder / 'log').glob('supervisor-*.log'))
    check('worker' in log and list((server.folder / 'log').glob('server-*.log')), 'commands: each has its log')


def test_drain():
    server = Supervised('drain')
    try:
        server.wait_for_worker()
        with ThreadPoolExecutor(1) as pool:
            slow = pool.submit(server.call, 'GET', '/trouble/sleep/1500')
            time.sleep(0.4)
            server.ask_to_stop()
            check(slow.result()[0] == 200, 'drain: Ctrl+Break lets the request under way finish')
        check(server.process.wait(10) == 0, 'drain: then it ends with 0')
    finally:
        server.stop()


def test_counts():
    server = Supervised('counts')
    try:
        server.wait_for_worker()
        for method, path, times in [('GET', '/customers', 3), ('GET', '/customers/99', 2), ('GET', '/trouble/raise', 1),
                                    ('GET', '/trouble/sleep/120', 1), ('GET', '/nothing', 1), ('GET', '/health/live', 4)]:
            for _ in range(times):
                server.call(method, path)
        services = server.ask('services')
        routes = {(route['method'], route['path']): route['counts'] for service in services['services']
                  for route in service['routes']}
        numbers = lambda counts: (counts['requests'], counts['clientErrors'], counts['failures'])
        check(numbers(routes['GET', '/customers']) == (3, 0, 0) and numbers(routes['GET', '/customers/:id']) == (2, 2, 0) and
              numbers(routes['GET', '/trouble/raise']) == (1, 0, 1), 'counts: by route', str(routes))
        slow = routes['GET', '/trouble/sleep/:ms']
        check(120 <= slow['averageMs'] < 400 and slow['longestMs'] == slow['averageMs'], 'counts: the time', str(slow))
        total = server.worker()['counts']
        check(numbers(total) == (8, 3, 1) and total['lastMinute']['requests'] == 8 and total['lastMinute']['failures'] == 1,
              'counts: of the server, without the health addresses', str(total))
        pools = server.ask('databases')['databases']
        check([(pool['name'], pool['kind'], pool['maxPool'], pool['inUse'], pool['waiting']) for pool in pools] ==
              [('main', 'sqlite', 4, 0, 0)] and pools[0]['idle'] >= 1, 'counts: the pools', str(pools))
        check(base.SIGNING_SECRET not in json.dumps([services, pools, server.ask('status')]), 'counts: no secret in an answer')
        text = server.config.read_bytes()
        check(server.worker()['configHash'] == hashlib.sha256(text).hexdigest(), 'counts: the configuration that runs')
    finally:
        server.stop()


def test_broken_configuration():
    """the supervisor stays and can be asked; the corrected file is taken at the next start"""
    server = Supervised('broken')
    try:
        first = server.wait_for_worker()
        good = server.config.read_text(encoding='utf-8')
        server.config.write_text('{"listen": ', encoding='utf-8')
        server.ask('restart')
        check(wait_for(lambda: server.ask('status').get('exchange', {}).get('error')) and server.wait_for_worker() == first,
              'broken: a restart leaves the server that serves alone', str(server.ask('status')))
        server.ask('stop')
        wait_for(lambda: server.ask('status')['state'] == 'stopped')
        server.ask('start')
        check(wait_for(lambda: server.ask('status').get('state') == 'waiting' and server.ask('status')['restarts'] >= 2),
              'broken: the supervisor stays and tries less and less often', str(server.ask('status')))
        check(server.ask('status')['lastExitCode'] == 1 and not is_running(first), 'broken: the exit code tells')
        server.config.write_text(good, encoding='utf-8')
        server.ask('start')
        check(server.wait_for_worker() and server.call('GET', '/customers')[0] == 200, 'broken: corrected, it serves again')
    finally:
        check(server.stop() == 0, 'broken: ends with 0')


def test_access():
    server = Supervised('access')
    try:
        process = server.wait_for_worker()
        for name, pipe in (('supervisor', server.pipe), ('worker', f'{server.pipe}-{process}')):
            with open(pipe, 'r+b', buffering=0) as stream:
                descriptor, text = ctypes.c_void_p(), wintypes.LPWSTR()
                result = advapi.GetSecurityInfo(wintypes.HANDLE(msvcrt.get_osfhandle(stream.fileno())), 6, 0x14, None, None, None,
                                                None, ctypes.byref(descriptor))
                assert result == 0, result
                advapi.ConvertSecurityDescriptorToStringSecurityDescriptorW(descriptor, 1, 0x14, ctypes.byref(text), None)
            entries = sorted(entry.split(')')[0] for entry in text.value.split('(')[1:])
            check(entries == sorted(['A;;FA;;;SY', 'A;;FA;;;BA', 'A;;FA;;;OW', 'ML;;NWNR;;;ME']),
                  f'access: the {name}\'s pipe is for the system, the administrators and its owner', text.value)

        reader = 'import sys; open(sys.argv[1], "r+b", buffering=0)'
        for level in ('same', 'low'):
            command = [sys.executable, '-I', '-c', reader, server.pipe]
            if level == 'low':
                script = server.folder / 'open_pipe.py'
                script.write_text(reader, encoding='utf-8')
                command = [str(LEVEL), str(server.folder), sys.executable, '-I', str(script), server.pipe]
            run = subprocess.run(command, capture_output=True, timeout=30, env=base.ENVIRONMENT)
            opened = b'PermissionError' not in run.stderr and b'Error' not in run.stderr
            check(opened == (level == 'same'), f'access: a program of {level} level at the pipe', run.stderr.decode('utf-8', 'replace'))
    finally:
        server.stop()


def test_lowered_worker():
    """what separates a service's worker from its supervisor, one level further down: no administrator is needed for it"""
    folder = WORK / 'lowered'
    made = Supervised('lowered')
    made.stop()
    services = folder / 'services'
    shutil.copytree(base.OUT / 'service', services, ignore=shutil.ignore_patterns('dcu*'))
    # SQLite makes a file beside the database: they have a folder of their own
    data = folder / 'data'
    data.mkdir()
    shutil.move(folder / 'erp.db', data / 'erp.db')
    for path in (folder / 'log', *(folder / 'log').iterdir(), data, data / 'erp.db'):
        label_low(path)
    config = json.loads(made.config.read_text(encoding='utf-8'))
    config['databases']['main']['uri'] = str(data / 'erp.db')
    made.config.write_text(json.dumps(config), encoding='utf-8')

    output = open(folder / 'output.txt', 'wb')
    made.process = subprocess.Popen([str(LEVEL), str(folder), str(base.SERVER), 'worker', str(made.config), '--services', str(services)],
                                    stdout=output, stderr=output, env=base.ENVIRONMENT)
    try:
        made.port = made.wait_for_port()
        status, added, _ = made.call('POST', '/customers', {'Name': 'low'})
        check(status == 201, 'lowered: the socket, the database and the token work', f'{status} {added} {made.text()}')
        check('may write to' not in made.text(), 'lowered: it finds its folders closed')
        check('/customers 201' in ''.join(path.read_text(encoding='utf-8') for path in (folder / 'log').glob('server-*.log')),
              'lowered: the log is written')
        run = subprocess.run([str(LEVEL), str(folder), str(LEVEL), 'write', str(services), str(folder), str(folder / 'log')],
                             capture_output=True, timeout=30, env=base.ENVIRONMENT)
        check(run.stdout.split() == [b'no', b'no', b'yes'], 'lowered: no writing to the services and the configuration',
              str(run.stdout))
    finally:
        (folder / 'stop').touch()
        made.process.wait(20)
        output.close()


def main():
    if '--no-build' not in sys.argv:
        with ThreadPoolExecutor(3) as pool:
            for folder, ok, text in pool.map(base.build, [base.ROOT / 'source' / 'server' / 'host', base.HERE / 'service',
                                                          base.HERE / 'worker']):
                check(ok, f'build: {folder.name}', text)
        if base.failures:
            return
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    tests = [test_restart, test_commands, test_drain, test_counts, test_broken_configuration, test_access, test_lowered_worker]
    with ThreadPoolExecutor(4) as pool:
        for test, result in [(test, pool.submit(test)) for test in tests]:
            try:
                result.result()
            except Exception as error:
                check(False, f'{test.__name__} broke off', repr(error))


if __name__ == '__main__':
    main()
    print('SUPERVISOR FAILED: ' + ', '.join(base.failures) if base.failures else 'SUPERVISOR OK')
    sys.exit(1 if base.failures else 0)
