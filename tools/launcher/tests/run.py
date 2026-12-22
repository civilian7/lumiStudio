"""The launcher against a GitHub of its own: a local server that answers like the releases API. Builds nothing:
lumi build tests\\launcher, tests\\app and tool first.   python -I tests\\run.py [test ...]"""
import base64, contextlib, hashlib, http.server, json, os, pathlib, shutil, subprocess, sys, threading, time, zipfile
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parents[1]
BUILT = ROOT / 'out' / 'tests'
WORK = ROOT / 'out' / 'work'
TOOL = ROOT / 'bin' / 'launchertool.exe'


def package(version, behave='', launcher=b'', names=(), inside=None):
    """a release's asset: the launcher and app"""
    path = WORK / f'pack-{os.urandom(4).hex()}.zip'
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('Test.exe', (BUILT / 'TestLauncher.exe').read_bytes() + launcher)
        z.write(BUILT / 'App.exe', 'app/App.exe')
        z.writestr('app/release.json', json.dumps({'version': inside or version}))
        z.writestr(f'app/only-{version}.txt', version)
        if behave:
            z.writestr('app/behave.txt', behave)
        for name in names:
            z.writestr(name, 'x')
    data = path.read_bytes()
    path.unlink()
    return data


class Site:
    """GitHub, and one installation that looks at it"""

    def __init__(self, name):
        self.home = WORK / name
        shutil.rmtree(self.home, ignore_errors=True)
        self.home.mkdir(parents=True)
        self.releases, self.files, self.asked, self.key, self.repository = [], {}, [], '', 'test/repo'
        self.silent, self.slow, self.readonly = '', 0, ''
        site = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                site.asked.append(self.path)
                if self.path.startswith(f'/repos/{site.repository}/releases?'):
                    body = json.dumps(site.releases).encode()
                else:
                    body = site.files.get(self.path)
                self.send_response(200 if body is not None else 404)
                self.send_header('Content-Length', str(len(body or b'')))
                self.end_headers()
                body = body or b''
                if site.slow and self.path.endswith('.zip'):
                    with contextlib.suppress(OSError):
                        for at in range(0, len(body), len(body) // 10 + 1):
                            self.wfile.write(body[at:at + len(body) // 10 + 1])
                            time.sleep(site.slow)
                else:
                    self.wfile.write(body)

            def log_message(self, *a):
                pass

        self.server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        self.url = f'http://127.0.0.1:{self.server.server_port}'
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def release(self, version, data=None, prefix='app-v', digest=True, sig=None, **more):
        name = f'app-{version}.zip'
        data = package(version) if data is None else data
        assets = [(name, data)] + ([(name + '.sig', sig)] if sig else [])
        entry = {'tag_name': prefix + version, 'draft': False, 'prerelease': False, 'assets': []}
        for file, content in assets:
            self.files[f'/get/{prefix}{version}/{file}'] = content
            entry['assets'].append({'name': file, 'size': len(content),
                                    'digest': 'sha256:' + hashlib.sha256(content).hexdigest() if digest else None,
                                    'browser_download_url': f'{self.url}/get/{prefix}{version}/{file}'})
        self.releases.insert(0, entry | more)

    def install(self, version, **k):
        path = self.home / 'first.zip'
        path.write_bytes(package(version, **k))
        with zipfile.ZipFile(path) as z:
            z.extractall(self.home / 'Test')
        path.unlink()

    @property
    def root(self):
        return self.home / 'Test'

    def start(self, args='', exe=None):
        env = os.environ | {'LAUNCHER_TEST_API': self.url, 'LAUNCHER_TEST_OUT': str(self.home / 'ran-'),
                            'LAUNCHER_TEST_KEY': self.key, 'LAUNCHER_TEST_SILENT': self.silent,
                            'LAUNCHER_TEST_READONLY': self.readonly, 'LOCALAPPDATA': str(self.home / 'local')}
        return subprocess.Popen(f'"{exe or self.root / "Test.exe"}" {args}', env=env, cwd=self.home)

    def run(self, args=''):
        code = self.start(args).wait(30)
        time.sleep(.3)
        return code

    def app(self, args):
        code = self.start(args, exe=self.root / 'app/App.exe').wait(30)
        time.sleep(.3)
        return code

    def wait_for(self, what):
        deadline = time.time() + 15
        while time.time() < deadline and not what():
            time.sleep(.1)
        time.sleep(.3)

    def ran(self):
        """(version, parameters, launcher, ready) of each start of the application"""
        rows = [p.read_text('utf-8-sig').strip() for p in sorted(self.home.glob('ran-*.txt'))]
        return [(json.loads(r.split('|')[0])['version'], *r.split('|')[1:]) for r in rows]

    def versions(self):
        return [r[0] for r in self.ran()]

    def check_now(self):
        state = self.root / 'update' / 'state.json'
        if state.exists():
            data = json.loads(state.read_text('utf-8-sig'))
            data.pop('checked', None)
            state.write_text(json.dumps(data), 'utf-8')

    def log(self):
        paths = [self.root / 'update' / 'launcher.log', *self.home.glob('local/lumi-launcher/*/launcher.log')]
        return ''.join(path.read_text('utf-8-sig') for path in paths if path.exists())

    @property
    def own(self):
        """the user's folder for an installation that needs rights"""
        return next(self.home.glob('local/lumi-launcher/*'))


def updates_at_the_next_start(s):
    s.install('1.0.0')
    s.release('1.1.0')
    s.run('"C:\\a b\\파일.zip" --x="1 2"')
    s.run()
    assert s.versions() == ['1.0.0', '1.1.0'], (s.ran(), s.log())
    assert s.ran()[0][1] == '"C:\\a b\\파일.zip" --x="1 2"', s.ran()
    assert not (s.root / 'app' / 'only-1.0.0.txt').exists() and (s.root / 'update/old/only-1.0.0.txt').exists()
    assert not (s.root / 'update/ready').exists() and not (s.root / 'update/download.zip').exists()


def picks_the_release(s):
    s.install('1.9.0')
    s.release('1.10.0')
    s.release('1.2.0')
    s.release('9.0.0', prefix='other-v')
    s.release('3.0.0', prerelease=True)
    s.release('4.0.0', draft=True)
    s.release('2.0.0-beta')
    s.run(); s.run()
    assert s.versions() == ['1.9.0', '1.10.0'], (s.ran(), s.log())


def never_goes_back(s):
    s.install('2.0.0')
    s.release('1.0.0')
    s.run(); s.run()
    assert s.versions() == ['2.0.0', '2.0.0'] and len(s.asked) == 1, s.asked


def looks_only_now_and_then(s):
    s.install('1.0.0')
    s.run(); s.run(); s.run()
    assert len(s.asked) == 1, s.asked
    assert s.run('--launcher-check') == 0 and len(s.asked) == 2 and len(s.ran()) == 3


def looks_for_the_program(s):
    s.install('1.0.0')
    s.run()
    assert not s.asked  # the program asks, not the launcher
    assert s.run('--launcher-check=due') == 0 and len(s.asked) == 1
    s.release('1.1.0', body='## New\n- 한글', published_at='2026-12-22T01:02:03Z', html_url='https://x/y')
    assert s.run('--launcher-check=due') == 0 and len(s.asked) == 1  # too soon
    state = s.root / 'update/state.json'
    known = json.loads(state.read_text('utf-8-sig'))
    state.write_text(json.dumps(known | {'checked': str(int(known['checked']) - 301)}), 'utf-8')
    assert s.run('--launcher-check=due') == 10 and len(s.asked) == 2  # five minutes later
    assert s.run('--launcher-check=due') == 10 and len(s.asked) == 2  # known already
    assert s.run('--launcher-check') == 10 and len(s.asked) == 3
    newest = json.loads((s.root / 'update/newest.json').read_text('utf-8-sig'))
    assert newest['version'] == '1.1.0' and newest['notes'] == '## New\n- 한글' and newest['page'] == 'https://x/y', newest
    assert newest['name'] == 'app-1.1.0.zip' and newest['size'] > 1e6, newest
    assert not (s.root / 'update/ready').exists() and s.versions() == ['1.0.0']
    s.releases.clear()
    assert s.run('--launcher-check') == 0 == s.run('--launcher-check=due')
    s.release('1.2.0', body=None)
    assert s.run('--launcher-check') == 10


def offline(s):
    s.install('1.0.0')
    s.server.shutdown(); s.server.server_close()
    s.run()
    assert s.versions() == ['1.0.0'] and 'check:' in s.log()
    assert s.run('--launcher-check') == 11


def damaged_download(s):
    s.install('1.0.0')
    s.release('1.1.0')
    path = next(p for p in s.files if p.endswith('.zip'))
    data = bytearray(s.files[path]); data[1000] ^= 1; s.files[path] = bytes(data)
    s.run(); s.run()
    assert s.versions() == ['1.0.0'] * 2 and 'digest' in s.log(), s.log()
    assert not (s.root / 'update/download.zip').exists()


def bad_archives(s):
    s.install('1.0.0')
    for version, data, word in (('1.1.0', package('1.1.0', names=['../out.txt']), 'leads out'),
                                ('1.2.0', package('1.2.0', names=['C:/out.txt']), 'leads out'),
                                ('1.3.0', package('1.3.0', inside='1.0.5'), 'another version'),
                                ('1.4.0', b'not a zip at all', 'check:')):
        s.release(version, data)
        assert s.run('--launcher-get') == 11, version
        assert word in s.log().splitlines()[-1], s.log()
    s.run()
    assert s.versions() == ['1.0.0'] and not (s.home / 'out.txt').exists() and not (s.root / 'out.txt').exists()
    s.release('1.5.0', digest=False)
    assert s.run('--launcher-get') == 11 and 'no digest' in s.log()


def crash_goes_back(s):
    s.install('1.0.0')
    s.release('1.1.0', package('1.1.0', behave='crash'))
    s.run(); s.run()
    assert s.versions() == ['1.0.0', '1.0.0'] and 'back to 1.0.0' in s.log(), (s.ran(), s.log())
    s.check_now(); s.run(); s.run()
    assert s.versions() == ['1.0.0'] * 4 and s.log().count('is ready') == 1, s.log()
    s.release('1.2.0'); s.check_now(); s.run(); s.run()
    assert s.versions()[-1] == '1.2.0'


def program_in_use(s):
    s.install('1.0.0')
    s.release('1.1.0')
    first = s.start('wait 5000')
    first.wait(30)
    s.run()
    assert s.versions() == ['1.0.0'] * 2 and 'in use' in s.log(), (s.ran(), s.log())
    assert (s.root / 'app/App.exe').exists()
    time.sleep(5)
    s.run()
    assert s.versions()[-1] == '1.1.0', s.log()


def launcher_replaced(s):
    s.install('1.0.0')
    os.rename(s.root / 'Test.exe', s.root / 'Renamed.exe')
    s.release('1.1.0', package('1.1.0', launcher=b'newer'))
    for _ in range(2):
        s.start(exe=s.root / 'Renamed.exe').wait(30)
    time.sleep(.3)
    assert s.versions() == ['1.0.0', '1.1.0'] and s.ran()[1][2] == 'Renamed.exe', s.ran()
    assert (s.root / 'Renamed.exe').read_bytes().endswith(b'newer') and not (s.root / 'Test.exe').exists()
    s.start(exe=s.root / 'Renamed.exe').wait(30)
    time.sleep(.3)
    assert not (s.root / 'update/launcher.old').exists() and len(s.ran()) == 3


def stopped_half_way(s):
    s.install('1.0.0')
    s.release('1.1.0')
    s.run()
    update = s.root / 'update'
    os.rename(s.root / 'app', update / 'old')  # stopped after the first rename
    s.run()
    assert s.versions() == ['1.0.0', '1.1.0'], (s.ran(), s.log())
    os.rename(s.root / 'app', update / 'gone')  # nothing ready: the old one comes back
    s.run()
    assert s.versions()[-1] == '1.0.0', s.log()


def restart_from_the_program(s):
    s.install('1.0.0')
    s.release('1.1.0')
    # the program is started by itself, as a file association would, and its launcher has never run
    assert s.app('get') % 100 == 10, s.log()
    s.app('restart')
    s.wait_for(lambda: len(s.ran()) == 3)
    rows = s.ran()
    assert rows[0][2] == 'Test.exe' and rows[1][3] == '1.1.0', rows
    assert rows[2][:2] == ('1.1.0', 'again "a b"'), (rows, s.log())
    assert s.app('result') == 1 and s.app('result') == 0  # done, and told once


def download_from_the_program(s):
    s.install('1.0.0')
    s.release('1.1.0')
    s.slow = .1
    assert s.app('get stop') == 111, s.log()  # it saw the progress and stopped
    assert not (s.root / 'update/ready').exists() and not (s.root / 'update/download.zip').exists()
    assert s.app('get') == 110, s.log()
    s.app('discard')
    assert not (s.root / 'update/ready').exists() and not (s.root / 'update/unpacked').exists()
    s.run()
    assert set(s.versions()) == {'1.0.0'}


def other_window_open(s):
    s.install('1.0.0')
    s.release('1.1.0')
    assert s.run('--launcher-get') == 10
    other = s.start('wait 6000', exe=s.root / 'app/App.exe')
    time.sleep(.5)
    s.app('restart')
    s.wait_for(lambda: len(s.ran()) == 3)
    assert s.versions() == ['1.0.0'] * 3 and s.app('result') == 2, (s.ran(), s.log())
    other.wait(30)
    s.run()
    assert s.versions()[-1] == '1.1.0'


def restart_into_a_crash(s):
    s.install('1.0.0')
    s.release('1.1.0', package('1.1.0', behave='crash'))
    assert s.run('--launcher-get') == 10
    s.app('restart')
    s.wait_for(lambda: len(s.ran()) == 2)
    assert s.versions() == ['1.0.0'] * 2 and s.app('result') == 3, (s.ran(), s.log())
    assert s.run('--launcher-check') == 0  # that version is not offered again


def update_after_the_program(s):
    s.install('1.0.0')
    s.run()
    s.release('1.1.0', package('1.1.0', behave='crash'))
    assert s.run('--launcher-get') == 10
    s.app('after')
    s.wait_for(lambda: (s.root / 'app/only-1.1.0.txt').exists())
    assert (s.root / 'app/only-1.1.0.txt').exists() and s.versions() == ['1.0.0'] * 2, (s.ran(), s.log())
    s.run()  # the trial is still to come: it crashes, and the old one runs
    assert s.versions() == ['1.0.0'] * 3 and 'back to 1.0.0' in s.log(), (s.ran(), s.log())


def signatures(s):
    key = s.home / 'key.txt'
    s.key = subprocess.run([TOOL, 'keygen', key], capture_output=True, text=True, check=True).stdout.strip()
    assert subprocess.run([TOOL, 'keygen', key], capture_output=True).returncode == 1
    s.install('1.0.0')
    data = package('1.1.0')
    asset = s.home / 'app-1.1.0.zip'
    asset.write_bytes(data)
    subprocess.run([TOOL, 'sign', key, asset], check=True)
    sig = pathlib.Path(str(asset) + '.sig').read_bytes()
    assert subprocess.run([TOOL, 'verify', s.key, asset]).returncode == 0
    with contextlib.suppress(ImportError):  # another implementation agrees
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
        Ed25519PublicKey.from_public_bytes(base64.b64decode(s.key)).verify(
            base64.b64decode(sig), f'app-1.1.0.zip\n{hashlib.sha256(data).hexdigest()}'.encode())
    s.release('1.1.0', data)
    assert s.run('--launcher-get') == 11 and 'not signed' in s.log()
    s.releases.clear(); s.release('1.2.0', package('1.2.0'), sig=sig)  # another asset's signature
    assert s.run('--launcher-get') == 11 and 'publisher' in s.log()
    s.releases.clear(); s.release('1.1.0', data, sig=sig)
    assert s.run('--launcher-get') == 10, s.log()


def first_download(s):
    s.install('1.0.0')
    shutil.rmtree(s.root / 'app')
    s.release('1.3.0')
    s.run('hello')
    assert [r[:2] for r in s.ran()] == [('1.3.0', 'hello')], (s.ran(), s.log())


def many_at_once(s):
    s.install('1.0.0')
    s.release('1.1.0')
    s.run()
    for p in [s.start(str(n)) for n in range(6)]:
        p.wait(40)
    time.sleep(1)
    assert s.versions() == ['1.0.0'] + ['1.1.0'] * 6, (s.ran(), s.log())


def uninstaller_beside(s):
    s.install('1.0.0')
    s.release('1.1.0')
    (s.root / 'unins000.exe').write_bytes(b'x')
    os.rename(s.root / 'Test.exe', s.root / 'Renamed.exe')
    assert s.app('get') % 100 == 10, (s.ran(), s.log())
    assert s.ran()[0][2] == 'Renamed.exe'


def needs_rights(s):
    s.install('1.0.0')
    s.release('1.1.0')
    s.readonly = '1'
    assert s.app('get') % 100 == 10, s.log()
    assert not (s.root / 'update').exists() and (s.own / 'ready/package.zip').exists()
    s.run()
    assert s.versions() == ['1.0.0'] * 2, s.ran()  # nobody is asked for rights at an ordinary start
    s.app('restart')
    s.wait_for(lambda: len(s.ran()) == 4)
    assert s.ran()[3][:2] == ('1.1.0', 'again "a b"'), (s.ran(), s.log())
    assert not (s.own / 'ready').exists() and not (s.root / 'update/download.zip').exists()
    assert not (s.root / 'update/ready').exists()
    assert s.app('result') == 1 and s.app('result') == 0
    s.release('1.2.0')
    assert s.app('get') % 100 == 10, s.log()
    s.app('discard')
    assert not (s.own / 'ready').exists()


def needs_rights_changed_archive(s):
    s.install('1.0.0')
    s.release('1.1.0')
    s.readonly = '1'
    assert s.run('--launcher-get') == 10
    (s.own / 'ready/package.zip').write_bytes(package('1.1.0', names=['app/evil.txt']))
    s.app('after')
    s.wait_for(lambda: (s.root / 'app/only-1.1.0.txt').exists())
    assert (s.root / 'app/only-1.1.0.txt').exists() and not (s.root / 'app/evil.txt').exists(), s.log()
    # and nothing at all when the release is not to be had
    s.release('1.2.0')
    assert s.run('--launcher-get') == 10
    s.server.shutdown(); s.server.server_close()
    s.app('after')
    s.wait_for(lambda: 'could not be put' in s.log())
    assert not (s.root / 'app/only-1.2.0.txt').exists() and s.app('result') == 4, s.log()


def needs_rights_crash(s):
    s.install('1.0.0')
    s.release('1.1.0', package('1.1.0', behave='crash'))
    s.readonly = '1'
    assert s.run('--launcher-get') == 10
    s.app('restart')
    s.wait_for(lambda: len(s.ran()) == 2)
    assert s.versions() == ['1.0.0'] * 2 and s.app('result') == 3, (s.ran(), s.log())
    assert s.run('--launcher-check') == 0


def needs_rights_in_use(s):
    s.install('1.0.0')
    s.release('1.1.0')
    s.readonly = '1'
    assert s.run('--launcher-get') == 10
    other = s.start('wait 5000', exe=s.root / 'app/App.exe')
    time.sleep(.5)
    s.app('restart')
    s.wait_for(lambda: len(s.ran()) == 3)
    assert s.versions() == ['1.0.0'] * 3 and s.app('result') == 2, (s.ran(), s.log())
    other.wait(30)
    s.app('restart')
    s.wait_for(lambda: len(s.ran()) == 6)
    assert s.versions()[-1] == '1.1.0', (s.ran(), s.log())


def really_not_writable(s):
    s.install('1.0.0')
    s.release('1.1.0')
    who = os.environ['USERNAME']
    subprocess.run(['icacls', s.root, '/deny', f'{who}:(OI)(CI)(WD,AD,DC,DE)'], check=True, capture_output=True)
    try:
        assert s.app('get') % 100 == 10, s.log()
        s.app('restart')  # here the raised launcher has no more rights than the other
        s.wait_for(lambda: len(s.ran()) == 3)
        assert s.versions() == ['1.0.0'] * 3 and s.app('result') == 4, (s.ran(), s.log())
        assert not (s.root / 'update').exists()
    finally:
        subprocess.run(['icacls', s.root, '/remove:d', who], check=True, capture_output=True)


TESTS = [uninstaller_beside, needs_rights, needs_rights_changed_archive, needs_rights_crash, needs_rights_in_use,
         really_not_writable, updates_at_the_next_start, picks_the_release, never_goes_back, looks_only_now_and_then, offline,
         damaged_download, bad_archives, crash_goes_back, program_in_use, launcher_replaced, stopped_half_way,
         looks_for_the_program, download_from_the_program, other_window_open, restart_into_a_crash,
         restart_from_the_program, update_after_the_program,
         signatures, first_download, many_at_once]


# with Silent: the launcher updates on its own
SILENT = {updates_at_the_next_start, picks_the_release, never_goes_back, looks_only_now_and_then, offline,
          damaged_download, crash_goes_back, program_in_use, launcher_replaced, stopped_half_way, many_at_once}


def one(test):
    site = Site(test.__name__)
    site.silent = '1' if test in SILENT else ''
    try:
        test(site)
        return test.__name__, ''
    except Exception as e:
        import traceback
        return test.__name__, traceback.format_exc(limit=-1).strip()
    finally:
        with contextlib.suppress(Exception):
            site.server.shutdown()


if __name__ == '__main__':
    WORK.mkdir(parents=True, exist_ok=True)
    chosen = [t for t in TESTS if not sys.argv[1:] or t.__name__ in sys.argv[1:]]
    with ThreadPoolExecutor(6) as pool:
        results = list(pool.map(one, chosen))
    for name, problem in results:
        print('FAIL' if problem else 'ok  ', name, problem)
    failed = sum(bool(p) for _, p in results)
    print(f'{len(results) - failed}/{len(results)} passed')
    sys.exit(failed > 0)
