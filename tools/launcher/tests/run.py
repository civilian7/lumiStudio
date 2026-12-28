"""The launcher against a GitHub of its own: a local server that answers like the releases API, and as a publisher's
own server with its list of releases (/site/app.json). Builds nothing:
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
        # the publisher's own server: '' none, 'server', or 'both' with GitHub behind it
        self.source, self.listed, self.list_body, self.list_status, self.cut = '', [], None, 200, False
        site = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                site.asked.append(self.path)
                status = 200
                if self.path.startswith(f'/repos/{site.repository}/releases?'):
                    body = json.dumps(site.releases).encode()
                elif self.path == site.LIST:
                    status = site.list_status
                    body = json.dumps({'format': 1, 'releases': site.listed}).encode() if site.list_body is None else site.list_body
                else:
                    body = site.files.get(self.path)
                self.send_response(status if body is not None else 404)
                self.send_header('Content-Length', str(len(body or b'')))
                self.end_headers()
                body = body or b''
                if site.cut and self.path.endswith('.zip'):
                    # the connection ends half way
                    self.wfile.write(body[:len(body) // 2])
                    self.wfile.flush()
                    self.close_connection = True
                elif site.slow and self.path.endswith('.zip'):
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

    LIST = '/site/app.json'

    def make_key(self):
        self.key_file = self.home / 'key.txt'
        self.key = subprocess.run([TOOL, 'keygen', self.key_file], capture_output=True, text=True, check=True).stdout.strip()

    def sign(self, name, data):
        """what launchertool writes beside an asset of that name"""
        folder = self.home / f'sign-{os.urandom(4).hex()}'
        folder.mkdir()
        (folder / name).write_bytes(data)
        subprocess.run([TOOL, 'sign', self.key_file, folder / name], check=True)
        return (folder / (name + '.sig')).read_text('ascii').strip()

    def publish(self, version, data=None, file=None, signature=None, **more):
        """a release on the publisher's server: the archive beside the list, and its entry there"""
        name = f'app-{version}.zip'
        data = package(version) if data is None else data
        self.files[f'/site/{name}'] = data
        entry = {'version': version, 'file': file or name, 'size': len(data), 'sha256': hashlib.sha256(data).hexdigest(),
                 'signature': self.sign(name, data) if signature is None else signature}
        entry |= more
        self.listed.append(entry)
        return entry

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
                            'LAUNCHER_TEST_READONLY': self.readonly, 'LOCALAPPDATA': str(self.home / 'local'),
                            'LAUNCHER_TEST_SERVER': self.url + self.LIST if self.source else '',
                            'LAUNCHER_TEST_SOURCE': self.source}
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


def others_are_seen(s):
    s.install('1.0.0')
    app = s.root / 'app/App.exe'
    assert s.app('others') == 50  # not itself
    helper = s.root / 'app/tools/Helper.exe'
    helper.parent.mkdir()
    shutil.copy(app, helper)
    beside = s.home / 'app2/App.exe'  # not of this installation, though its folder's name begins alike
    beside.parent.mkdir()
    shutil.copy(app, beside)
    shutil.copy(s.root / 'app/release.json', beside.parent)
    shutil.copy(s.root / 'app/release.json', helper.parent)
    running = [s.start('wait 60000', exe=exe) for exe in (app, app, helper, beside)]
    try:
        time.sleep(.5)
        assert s.app('others') == 53
        for other in running[:3]:
            other.kill()
            other.wait()
        assert s.app('others') == 50
    finally:
        for other in running:
            other.kill()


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


def last(s):
    return s.log().splitlines()[-1]


def zips(s):
    return [path for path in s.asked if path.endswith('.zip')]


def server_updates(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    s.publish('1.0.5')
    s.publish('1.1.0', notes='## New\n- 한글', published='2026-12-25T01:02:03Z', page='https://x/y')
    s.publish('2.0.0-beta')
    s.run()
    assert not s.asked  # the program asks, not the launcher
    assert s.run('--launcher-check') == 10, s.log()
    newest = json.loads((s.root / 'update/newest.json').read_text('utf-8-sig'))
    assert newest['version'] == '1.1.0' and newest['notes'] == '## New\n- 한글' and newest['page'] == 'https://x/y', newest
    assert newest['name'] == 'app-1.1.0.zip' and newest['size'] > 1e6 and newest['published'].startswith('2026-12-25'), newest
    assert s.asked == [s.LIST], s.asked  # GitHub is not asked, and nothing is fetched by a look
    assert s.run('--launcher-get') == 10, s.log()
    s.run()
    assert s.versions() == ['1.0.0', '1.1.0'], (s.ran(), s.log())
    assert zips(s) == ['/site/app-1.1.0.zip'] and not any('/repos/' in path for path in s.asked), s.asked
    assert s.run('--launcher-check') == 0
    # the file's address from the server's root, and in full
    s.publish('1.2.0', file='/site/app-1.2.0.zip')
    assert s.run('--launcher-get') == 10, s.log()
    s.publish('1.3.0', file=f'{s.url}/site/app-1.3.0.zip')
    assert s.run('--launcher-get') == 10, s.log()
    s.run()
    assert s.versions()[-1] == '1.3.0', (s.ran(), s.log())


def server_first_download(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    shutil.rmtree(s.root / 'app')
    s.publish('1.3.0')
    s.run('hello')
    assert [r[:2] for r in s.ran()] == [('1.3.0', 'hello')], (s.ran(), s.log())


def server_needs_a_key(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    s.publish('1.1.0')
    s.key = ''  # a launcher that names a server and no key
    assert s.run('--launcher-check') == 11 and 'PublicKey' in last(s), s.log()
    assert s.run('--launcher-get') == 11 and 'PublicKey' in last(s), s.log()
    s.run(); s.run()
    assert s.versions() == ['1.0.0'] * 2 and not s.asked, (s.ran(), s.asked)  # the program runs; the server is not asked


def server_signatures(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    s.publish('1.1.0', signature='')
    assert s.run('--launcher-get') == 11 and 'not signed' in last(s), s.log()
    assert not zips(s), s.asked  # what cannot be checked is not fetched
    older = s.publish('1.2.0')
    s.publish('1.3.0', signature=older['signature'])  # another asset's signature
    assert s.run('--launcher-get') == 11 and 'publisher' in last(s), s.log()
    s.publish('1.4.0', signature='not base64 at all !')
    assert s.run('--launcher-get') == 11 and 'publisher' in last(s), s.log()
    s.publish('1.5.0', signature=base64.b64encode(os.urandom(64)).decode())
    assert s.run('--launcher-get') == 11 and 'publisher' in last(s), s.log()
    # signed, but with a key that is not the launcher's
    other = Site(s.home.name + '-other')
    other.make_key()
    other.server.shutdown()
    data = package('1.6.0')
    s.publish('1.6.0', data, signature=other.sign('app-1.6.0.zip', data))
    assert s.run('--launcher-get') == 11 and 'publisher' in last(s), s.log()
    assert not (s.root / 'update/ready').exists() and not (s.root / 'update/download.zip').exists()
    s.publish('1.7.0')
    assert s.run('--launcher-get') == 10, s.log()


def server_wrong_digest(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    s.publish('1.1.0')
    data = bytearray(s.files['/site/app-1.1.0.zip']); data[1000] ^= 1; s.files['/site/app-1.1.0.zip'] = bytes(data)
    assert s.run('--launcher-get') == 11 and 'digest' in last(s), s.log()
    # the server gives the digest too: a changed file with its own digest has the signature against it
    s.listed[-1]['sha256'] = hashlib.sha256(data).hexdigest()
    assert s.run('--launcher-get') == 11 and 'publisher' in last(s), s.log()
    s.publish('1.2.0', sha256='12ab')
    assert s.run('--launcher-get') == 11 and 'no digest' in last(s), s.log()
    s.run()
    assert s.versions() == ['1.0.0'] and not (s.root / 'update/ready').exists(), (s.ran(), s.log())


def server_never_goes_back(s):
    s.source = 'server'
    s.make_key()
    s.install('2.0.0')
    old = package('1.0.0')
    signed = s.publish('1.0.0', old)
    assert s.run('--launcher-check') == 0 and s.run('--launcher-get') == 0, s.log()
    assert not zips(s), s.asked
    # the old archive under a new version's name: the signature says the name, and the name the version
    s.files['/site/app-3.0.0.zip'] = old
    s.listed.append(signed | {'version': '3.0.0', 'file': 'app-3.0.0.zip'})
    assert s.run('--launcher-get') == 11 and 'publisher' in last(s), s.log()
    # under its own name, called a new version
    s.listed[-1]['file'] = 'app-1.0.0.zip'
    assert s.run('--launcher-get') == 11 and 'is not app-3.0.0.zip' in last(s), s.log()
    s.run(); s.run()
    assert s.versions() == ['2.0.0'] * 2, (s.ran(), s.log())


def server_broken_list(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    s.publish('1.1.0')
    good = json.dumps({'format': 1, 'releases': s.listed})
    for body in (good[:len(good) // 2], '[]', '<html>404</html>', '', json.dumps({'format': 2, 'releases': s.listed}),
                 json.dumps({'releases': s.listed}), json.dumps({'format': 1, 'releases': {}}),
                 json.dumps({'format': 1, 'releases': ['1.1.0']})):
        s.list_body = body.encode()
        assert s.run('--launcher-get') == 11 and 'not a list' in last(s), (body[:40], s.log())
    s.list_body, s.list_status = None, 404
    assert s.run('--launcher-check') == 11 and 'HTTP 404' in last(s), s.log()
    s.list_status = 200
    s.listed.append({'version': '1.2.0'})
    assert s.run('--launcher-get') == 11 and 'names no file' in last(s), s.log()
    s.run()
    assert s.versions() == ['1.0.0'] and not zips(s), (s.ran(), s.asked)
    del s.listed[-1]
    assert s.run('--launcher-get') == 10, s.log()


def server_too_long(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    s.publish('1.1.0', notes='x' * (1024 * 1024))  # a list over its megabyte
    assert s.run('--launcher-check') == 11 and 'too long' in last(s), s.log()
    s.listed.clear()
    entry = s.publish('1.1.0')
    entry['size'] -= 1000  # the file is longer than the list says: no more than that is read
    assert s.run('--launcher-get') == 11 and 'too long' in last(s), s.log()
    assert not (s.root / 'update/download.zip').exists()
    entry['size'] += 2000
    assert s.run('--launcher-get') == 11 and 'another size' in last(s), s.log()
    for size in (3 * 1024 ** 3, 0, -5, '12', None):
        entry['size'] = size
        assert s.run('--launcher-get') == 11 and 'no size' in last(s), (size, s.log())
    assert not (s.root / 'update/ready').exists() and len(zips(s)) == 2, s.asked
    entry['size'] = len(s.files['/site/app-1.1.0.zip'])
    assert s.run('--launcher-get') == 10, s.log()


def server_other_host(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    port = s.server.server_port
    for file, word in ((f'http://localhost:{port}/site/app-1.1.0.zip', 'another server'),  # the same machine by another name
                       (f'http://127.0.0.1:{port + 1}/site/app-1.1.0.zip', 'another server'),
                       (f'http://127.0.0.1:{port}@localhost/site/app-1.1.0.zip', 'another server'),
                       (f'//localhost:{port}/site/app-1.1.0.zip', 'names no file'),
                       ('ftp://127.0.0.1/app-1.1.0.zip', 'another server'),
                       ('../site/app-1.1.0.zip', 'names no file'), ('..\\app-1.1.0.zip', 'names no file'),
                       ('app-1.1.0.zip?x=1', 'names no file')):
        s.listed.clear()
        s.publish('1.1.0', file=file)
        assert s.run('--launcher-get') == 11 and word in last(s), (file, s.log())
    s.run()
    assert s.versions() == ['1.0.0'] and not zips(s), (s.ran(), s.asked)


def server_cut_off(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    s.publish('1.1.0')
    s.cut = True
    assert s.run('--launcher-get') == 11, s.log()
    assert not (s.root / 'update/ready').exists() and not (s.root / 'update/download.zip').exists()
    s.run()
    assert s.versions() == ['1.0.0'], s.ran()
    s.cut = False
    assert s.run('--launcher-get') == 10, s.log()
    s.run()
    assert s.versions()[-1] == '1.1.0', (s.ran(), s.log())


def server_needs_rights(s):
    s.source = 'server'
    s.make_key()
    s.install('1.0.0')
    s.publish('1.1.0')
    s.readonly = '1'
    assert s.app('get') % 100 == 10, s.log()
    # the launcher with the rights checks the archive against the list again
    (s.own / 'ready/package.zip').write_bytes(package('1.1.0', names=['app/evil.txt']))
    s.app('restart')
    s.wait_for(lambda: len(s.ran()) == 3)
    assert s.ran()[2][:2] == ('1.1.0', 'again "a b"'), (s.ran(), s.log())
    assert not (s.root / 'app/evil.txt').exists() and s.app('result') == 1, s.log()


def server_then_github(s):
    s.source = 'both'
    s.make_key()
    s.install('1.0.0')
    data = package('1.1.0')
    s.publish('1.1.0', data)
    s.release('1.2.0')  # GitHub has more, but the server answers: it is not asked
    assert s.run('--launcher-get') == 10, s.log()
    assert not any('/repos/' in path for path in s.asked), s.asked
    s.run()
    assert s.versions() == ['1.1.0'] and s.run('--launcher-check') == 0, (s.ran(), s.log())
    assert not any('/repos/' in path for path in s.asked), s.asked
    # the server is away: GitHub, and the same key
    s.list_status = 500
    assert s.run('--launcher-get') == 11 and 'not signed' in last(s), s.log()
    newer = package('1.3.0')
    s.release('1.3.0', newer, sig=s.sign('app-1.3.0.zip', newer).encode())
    assert s.run('--launcher-get') == 10, s.log()
    s.run()
    assert s.versions()[-1] == '1.3.0', (s.ran(), s.log())
    s.list_status, s.list_body = 200, b'{'
    newest = package('1.4.0')
    s.release('1.4.0', newest, sig=s.sign('app-1.4.0.zip', newest).encode())
    assert s.run('--launcher-check') == 10, s.log()


TESTS = [uninstaller_beside, needs_rights, needs_rights_changed_archive, needs_rights_crash, needs_rights_in_use,
         really_not_writable, updates_at_the_next_start, picks_the_release, never_goes_back, looks_only_now_and_then, offline,
         damaged_download, bad_archives, crash_goes_back, program_in_use, launcher_replaced, stopped_half_way,
         looks_for_the_program, download_from_the_program, other_window_open, others_are_seen, restart_into_a_crash,
         restart_from_the_program, update_after_the_program,
         signatures, first_download, many_at_once,
         server_updates, server_first_download, server_needs_a_key, server_signatures, server_wrong_digest,
         server_never_goes_back, server_broken_list, server_too_long, server_other_host, server_cut_off,
         server_needs_rights, server_then_github]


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
