"""Application services, through tests/app/AppTest.exe (run by run_tests.py).

Folders, settings (layers, attributes, migration, secrets, outside changes),
the command line, remembered window state, instances and elevated tasks.
Everything runs under LUMI_APP_ROOT in a temporary folder: the user's own
AppData is never touched.
"""
import json
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

FLAGS = getattr(subprocess, 'CREATE_NO_WINDOW', 0)


def run_all(check, exe: Path):
    root = Path(tempfile.mkdtemp(prefix='lumi-app-'))
    env = dict(os.environ, LUMI_APP_ROOT=str(root))
    result_file = root / 'result.txt'

    def run(*args, extra_env=None, timeout=60):
        if result_file.exists():
            result_file.unlink()
        proc = subprocess.run([str(exe), '-o', str(result_file), *args], capture_output=True, timeout=timeout,
                              env=dict(env, **(extra_env or {})), creationflags=FLAGS)
        values = {}
        if result_file.exists():
            for line in result_file.read_text(encoding='utf-8-sig').splitlines():
                name, _, value = line.partition('=')
                values[name] = value
        return proc.returncode, values, proc.stderr.decode('utf-8', 'replace') + proc.stdout.decode('utf-8', 'replace')

    user_file = root / 'config' / 'settings.json'

    def user_json():
        return json.loads(user_file.read_text(encoding='utf-8')) if user_file.exists() else None

    try:
        # what the application owns is destroyed before the units end (a data module's database needs its unit)
        code, _, text = run('exitorder')
        report = Path(str(result_file) + '.exit')
        state = report.read_text(encoding='utf-8-sig').strip() if report.exists() else '(not written)'
        check(code == 0 and state == 'state=alive', 'app services: components are destroyed before the units end',
              f'{code} {state} {text}')

        # folders
        code, v, _ = run('paths')
        check(code == 0 and v.get('config') == str(root / 'config') and v.get('data') == str(root / 'data')
              and v.get('machine') == str(root / 'machine') and v.get('appid') == 'LumiTests.AppTest',
              'app: folders under LUMI_APP_ROOT, AppUserModelID from Company.Title', str(v))
        plain_env = {k: val for k, val in env.items() if k != 'LUMI_APP_ROOT'}
        proc = subprocess.run([str(exe), 'paths', '-o', str(result_file)], env=plain_env, capture_output=True,
                              timeout=60, creationflags=FLAGS)
        lines = dict(l.partition('=')[::2] for l in result_file.read_text(encoding='utf-8-sig').splitlines())
        appdata = os.environ['APPDATA']
        check(proc.returncode == 0 and lines.get('config') == os.path.join(appdata, 'Lumi Tests', 'AppTest')
              and lines.get('data') == os.path.join(os.environ['LOCALAPPDATA'], 'Lumi Tests', 'AppTest'),
              'app: folders from the known folders (Company\\Title)', lines.get('config', ''))

        # System.AppInfo: Application's identity and folders for code below the screen
        code, v, text = run('appinfo')
        exe_dir_plain = exe.resolve().parent
        check(code == 0 and v.get('same') == 'True' and v.get('resources') == str(exe_dir_plain / 'data')
              and v.get('portable') == 'False' and v.get('resource-title') == 'AppTest 제목'
              and v.get('renamed') == str(root / 'config') and v.get('refused') == 'True',
              'app: TAppInfo is Application\'s identity, title resource through LoadStr, renaming refused after settings',
              f'{v} {text}')
        proc = subprocess.run([str(exe), 'appinfo', '-o', str(result_file)], env=plain_env, capture_output=True,
                              timeout=60, creationflags=FLAGS)
        lines = dict(l.partition('=')[::2] for l in result_file.read_text(encoding='utf-8-sig').splitlines())
        check(proc.returncode == 0 and lines.get('renamed') == os.path.join(appdata, 'Lumi Tests', 'Renamed')
              and 'refused' not in lines,
              'app: the folders follow a new Title', str(lines))
        check(proc.returncode == 0 and lines.get('odd-title') == os.path.join(appdata, 'Lumi Tests', 'Order _A__ 1', '2_')
              and lines.get('odd-title-problem') == '',
              'app: a title with characters no file name has names a folder Windows can make', str(lines))
        marker = exe_dir_plain / 'portable'
        portable_root = exe_dir_plain / 'userdata'
        marker.write_text('', encoding='utf-8')
        try:
            proc = subprocess.run([str(exe), 'appinfo', '-o', str(result_file)], env=plain_env, capture_output=True,
                                  timeout=60, creationflags=FLAGS)
            lines = dict(l.partition('=')[::2] for l in result_file.read_text(encoding='utf-8-sig').splitlines())
        finally:
            marker.unlink()
            shutil.rmtree(portable_root, ignore_errors=True)
        check(proc.returncode == 0 and lines.get('portable') == 'True'
              and lines.get('config') == str(portable_root / 'config')
              and lines.get('resources') == str(exe_dir_plain / 'data'),
              'app: a "portable" file keeps the writable folders in userdata beside the executable, apart from data',
              str(lines))

        # the application's own values and the executable's names
        code, v, _ = run('config-write')
        config_file = root / 'config' / 'config.json'
        check(code == 0 and v.get('url') == 'https://x.example/한글' and v.get('port') == '8443'
              and v.get('maximized') == 'True' and v.get('ratio') == 'True' and v.get('missing') == 'default'
              and v.get('wrongtype') == '7' and v.get('gone') == 'False'
              and v.get('names') == 'Server.Url|Server.Port' and v.get('file') == str(config_file),
              'app: Config writes and reads values by name, defaults for missing or mismatched', str(v))
        saved = json.loads(config_file.read_text(encoding='utf-8')) if config_file.exists() else {}
        check(saved.get('Server', {}).get('Port') == 8443 and 'Gone' not in saved,
              'app: Config is saved at once, a dotted name is a group', str(saved))
        code, v, _ = run('config-read')
        check(code == 0 and v.get('url') == 'https://x.example/한글' and v.get('port') == '8443',
              'app: Config values are there in the next run', str(v))
        exe = exe.resolve()
        exe_dir = str(exe.parent) + os.sep
        check(v.get('exename', '').lower() == str(exe).lower() and v.get('exepath', '').lower() == exe_dir.lower()
              and v.get('full', '').lower() == os.path.normpath(exe_dir + '..\\x\\y.db').lower()
              and v.get('fullabs') == 'C:\\a\\b.txt',
              'app: ExeName, ExePath, FullPath (relative to the executable)', str(v))

        # an object's settings in Config: the settings' attributes, a group in the file
        code, v, _ = run('config-object-write')
        saved = json.loads(config_file.read_text(encoding='utf-8'))
        group = saved.get('settings', {})
        check(code == 0 and group.get('server_url') == 'https://obj.example' and group.get('PageSize') == 99
              and group.get('Mode') == 'tmThorough' and group.get('Window', {}).get('Width') == 1024
              and 'LastError' not in group and 'ApiToken' not in group and saved.get('copy') == group
              and saved.get('Server', {}).get('Port') == 8443,
              'app: Config.WriteObject keeps keys from [Persistent], leaves out [Transient] and [Secret]', str(saved))
        code, v, _ = run('config-object-read')
        check(code == 0 and v.get('found') == 'True' and v.get('none') == 'False' and v.get('url') == 'https://obj.example'
              and v.get('page') == '50' and v.get('problems') == '1' and v.get('mode') == 'thorough'
              and v.get('width') == '1024' and v.get('error') == '' and v.get('token') == '',
              'app: Config.ReadObject sets what the file has, reports a wrong type', str(v))

        # command line
        code, v, _ = run('parse', 'x', '--verbose', '-n', '3', '--wait-ms=250', '--mode', 'tmThorough', '-I', 'a.txt',
                         '--include=b.txt', '--', '--literal')
        check(code == 0 and v.get('verbose') == 'True' and v.get('max') == '3' and v.get('wait_ms') == '250'
              and v.get('mode') == 'tmThorough' and v.get('includes') == 'a.txt|b.txt'
              and v.get('commands') == 'parse|x|--literal',
              'command line: long, short, =value, enum, repeated, -- (GNU)', str(v))
        check(v.get('split') == 'a|b c|d"e|f\\|g\\\\h', 'command line: split by Windows rules (CommandLineToArgvW)',
              v.get('split', ''))
        code, _, out = run('parse', '-vn', '4')
        check(code == 0, 'command line: combined short options -vn 4', out)
        code, _, out = run('--bogus', 'parse', '--max=abc')
        check(code == 2 and 'unknown option --bogus' in out and '--max: "abc": an integer was expected' in out,
              'command line: errors name the option, exit code 2', out.strip())
        code, _, out = run()
        check(code == 2 and 'COMMAND is required' in out, 'command line: [Required] arguments', out.strip())
        code, _, out = run('--help')
        check(code == 0 and 'Usage: AppTest.exe [options] COMMAND...' in out and '-n, --max=N' in out
              and '--mode=tmFast|tmThorough' in out and '(default: 1)' in out,
              'command line: --help made from the declarations', out.splitlines()[0] if out else '')

        # settings: defaults, attributes, layers
        code, v, _ = run('settings-print')
        check(code == 0 and v.get('page_size') == '50' and v.get('window_width') == '800'
              and v.get('greeting') == '안녕하세요' and v.get('ratio') == '1.5' and v.get('problems') == '',
              'settings: defaults are the object\'s values', str(v))
        (root / 'machine').mkdir(parents=True, exist_ok=True)
        (root / 'machine' / 'settings.json').write_text('{ "PageSize": 100, "server_url": "https://corp" }',
                                                        encoding='utf-8')
        code, v, _ = run('settings-print')
        check(v.get('page_size') == '100' and v.get('server_url') == 'https://corp',
              'settings: the machine layer, [Persistent(\'server_url\')] key', str(v))
        code, v, _ = run('settings-save', 'Dark=true', 'Greeting="반가워요"', 'PageSize=100', 'Window.Width=1024',
                         'ApiToken="tok-123"', 'LastError="boom"')
        saved = user_json()
        check(code == 0 and saved == {'$version': 2, 'Dark': True, 'Greeting': '반가워요', 'Window': {'Width': 1024}},
              'settings: Save writes only the user\'s changes (no machine values, [Transient], [Secret])',
              json.dumps(saved, ensure_ascii=False))
        check(not list((root / 'config').glob('*.tmp')), 'settings: atomic save leaves no temporary file')
        code, v, _ = run('settings-print')
        check(v.get('api_token') == 'tok-123' and v.get('dark') == 'True' and v.get('window_width') == '1024',
              'settings: [Secret] comes back from the Credential Manager', str(v))
        code, v, _ = run('settings-print', '--set', 'PageSize=7', '--set=Mode=tmThorough',
                         extra_env={'APPTEST_WINDOW_WIDTH': '640'})
        check(v.get('page_size') == '7' and v.get('mode') == 'tmThorough' and v.get('window_width') == '640',
              'settings: --set and APPTEST_* override', str(v))
        code, v, _ = run('settings-save', 'Dark=false', '--set', 'PageSize=7')
        saved = user_json()
        check(code == 0 and 'PageSize' not in saved and 'Dark' not in saved and saved.get('Greeting') == '반가워요',
              'settings: an override is not saved; back to the default removes the key',
              json.dumps(saved, ensure_ascii=False))
        run('settings-save', 'ApiToken=""')
        code, v, _ = run('settings-print')
        check(v.get('api_token') == '', 'settings: an empty [Secret] is deleted', v.get('api_token', '?'))

        # settings: wrong values, migration
        user_file.write_text('{ "$version": 1, "Size": 33, "Nope": 1, "Dark": "yes", "Mode": "tmSlow" }',
                             encoding='utf-8')
        code, v, _ = run('settings-print')
        problems = v.get('problems', '')
        check(code == 0 and v.get('page_size') == '33' and 'Nope: unknown setting' in problems
              and 'Dark: true or false was expected' in problems
              and 'Mode: one of tmFast, tmThorough was expected' in problems,
              'settings: migration (Size -> PageSize), problems reported, not raised', problems)
        saved = user_json()
        check(saved.get('$version') == 2 and saved.get('PageSize') == 33 and saved.get('Nope') == 1,
              'settings: the migrated file is saved, unknown keys kept', json.dumps(saved))
        user_file.write_text('{ broken', encoding='utf-8')
        code, v, _ = run('settings-print')
        check(code == 0 and 'settings.json' in v.get('problems', '') and v.get('page_size') == '100',
              'settings: a broken file is a problem, the other layers still apply', v.get('problems', ''))
        user_file.unlink()
        code, v, _ = run('settings-watch', '{ "$version": 2, "PageSize": 77 }')
        check(v.get('changed_before') == 'False' and v.get('changed_after') == 'True' and v.get('page_size') == '77',
              'settings: a file changed outside is read again, OnChanged runs', str(v))

        # secrets
        code, v, _ = run('secrets')
        check(v.get('read') == '비밀 value' and v.get('after_delete') == '<none>',
              'secrets: Credential Manager write, read, delete', str(v))

        # window state (a hidden window: never shown)
        code, v, _ = run('state')
        check(code == 0 and v.get('restore_without_state') == 'False' and v.get('restored') == 'True'
              and v.get('bounds') == '120,110,640,420' and v.get('restored_off_screen') == 'False',
              'state: saved, restored, ignored when its monitor is gone', str(v))

        # instances: a second start hands over its command line and ends
        first_out = root / 'first.txt'
        first = subprocess.Popen([str(exe), 'instance', '--wait-ms=20000', '-o', str(first_out)], env=env,
                                 creationflags=FLAGS)
        deadline = time.time() + 20
        while time.time() < deadline:
            try:
                if 'ready' in first_out.read_text('utf-8-sig'):
                    break
            except OSError:
                # not there yet, or being replaced
                pass
            time.sleep(0.1)
        second = subprocess.run([str(exe), 'instance', 'hello world', '--verbose', '-o', str(root / 'second.txt')],
                                env=env, timeout=30, creationflags=FLAGS)
        first.wait(timeout=30)
        received = dict(l.partition('=')[::2] for l in first_out.read_text('utf-8-sig').splitlines()).get('received', '')
        check(second.returncode == 0 and not (root / 'second.txt').exists(),
              'instances: MaxInstances = 1, a second start ends', f'exit {second.returncode}')
        check(received.startswith('instance|hello world|--verbose|-o|') and ' in ' in received,
              'instances: the running copy gets the arguments and directory', received)
        # N = 2: two run, the third hands over
        outs = [root / f'two{i}.txt' for i in range(2)]
        copies = [subprocess.Popen([str(exe), 'instance', '-n', '2', '--wait-ms=20000', '-o', str(o)], env=env,
                                   creationflags=FLAGS) for o in outs]
        deadline = time.time() + 20
        while time.time() < deadline and not all(o.exists() for o in outs):
            time.sleep(0.1)
        both_running = all(c.poll() is None for c in copies)
        third = subprocess.run([str(exe), 'instance', '-n', '2', '-o', str(root / 'third.txt')], env=env, timeout=30,
                               creationflags=FLAGS)
        for c in copies:
            c.wait(timeout=30)
        check(both_running and third.returncode == 0 and not (root / 'third.txt').exists(),
              'instances: MaxInstances = 2 lets two run, the third hands over')

        # elevated tasks: the elevated copy's side (without the UAC prompt)
        request = root / 'request.txt'
        echo_out = root / 'echo.txt'
        request.write_text('\0'.join(['echo', str(echo_out), 'a b', '한글']), encoding='utf-8')
        proc = subprocess.run([str(exe), '--lumi-elevated', str(request)], timeout=30, creationflags=FLAGS)
        check(proc.returncode == 3 and echo_out.read_text('utf-8-sig') == 'a b|한글'
              and request.read_text('utf-8-sig') == '',
              'elevated task: runs by name with its arguments, result is the exit code', f'exit {proc.returncode}')
        request.write_text('fail', encoding='utf-8')
        proc = subprocess.run([str(exe), '--lumi-elevated', str(request)], timeout=30, creationflags=FLAGS)
        check(proc.returncode == 1 and request.read_text('utf-8-sig') == 'the task failed on purpose',
              'elevated task: its error message comes back', request.read_text('utf-8-sig'))
        request.write_text('nosuch', encoding='utf-8')
        proc = subprocess.run([str(exe), '--lumi-elevated', str(request)], timeout=30, creationflags=FLAGS)
        check(proc.returncode == 1 and 'no elevated task "nosuch"' in request.read_text('utf-8-sig'),
              'elevated task: an unknown task is an error', request.read_text('utf-8-sig'))
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == '__main__':
    failures = []

    def check(ok, name, detail=''):
        print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail else ''))
        if not ok:
            failures.append(name)

    run_all(check, Path(__file__).resolve().parents[2] / 'out' / 'tests' / 'app' / 'AppTest.exe')
    print(f'APP_TESTS {"OK" if not failures else "FAIL"} failures={len(failures)}')
