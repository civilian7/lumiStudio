"""Platform MVP tests. Run: python -I tests/run_tests.py

1. customers sample: `lumi test` (build, form check, REST server, self-test) - only with LUMI_TEST_CUSTOMERS=1
2. negative projects: the build fails with the expected codes at the expected lines
3. language server: an LSP session publishes the same diagnostics
4. generated Windows bindings (source/rtl/win32): structure sizes equal MSVC's
5. design host: lumidesign loads the design-time packages and checks design mode
6. repeatability: the sample's self-test three more times (tests/stress.ps1 -Runs 40 for a long run) - with LUMI_TEST_CUSTOMERS=1

Exit code 0 when every check passes. Prints one line per check."""

import json
import os
from pathlib import Path
import subprocess
import sys

# a detail with characters the console's code page lacks (a Korean message) must not stop the run
sys.stdout.reconfigure(encoding='utf-8', errors='replace')

ROOT = Path(__file__).resolve().parent.parent
# programs run on bin's packages and native libraries, as lumi runs them: nothing is copied beside them
os.environ['PATH'] = str(ROOT / 'bin') + os.pathsep + os.environ.get('PATH', '')
# a server started by a test listens on this PC only: no question of the firewall stops the run
os.environ.setdefault('LUMI_LOCAL_ONLY', '1')
# what the tests make (projects, reports) goes in the project's out/tests, not the system's temporary folder
TEST_OUT = ROOT / 'out' / 'tests'
TEST_OUT.mkdir(parents=True, exist_ok=True)
LUMI = ROOT / 'bin' / 'lumi.exe'
LSP = ROOT / 'bin' / 'lumilsp.exe'
FLAGS = 0x08000000 if os.name == 'nt' else 0
failures = []
run_program = subprocess.run


def run_in_time(arguments, **options):
    """a program that takes longer than its timeout is a failed check, not the end of the run"""
    try:
        return run_program(arguments, **options)
    except subprocess.TimeoutExpired as late:
        name = ' '.join(Path(str(part)).name for part in arguments[:4])
        print(f'[LATE] {name}: stopped after {late.timeout} s', flush=True)
        said = [part or b'' for part in (late.stdout, late.stderr)]
        if options.get('text'):
            said = [part.decode('utf-8', 'replace') if isinstance(part, bytes) else part for part in said]
        return subprocess.CompletedProcess(arguments, -1, *said)


subprocess.run = run_in_time


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail else ''))
    if not ok:
        failures.append(name)


def lumi(command, project):
    run = subprocess.run([str(LUMI), command, str(project), '--json'], capture_output=True,
                         timeout=900, creationflags=FLAGS)
    text = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    return run.returncode, json.loads(text[-1]) if text else {}


def codes_at(result):
    return {(Path(d['file']).name, d['line'], d['code']) for d in result.get('diagnostics', [])}


# 1. sample (not in the default run: it starts a REST server and drives a window; LUMI_TEST_CUSTOMERS=1 runs it)
RUN_CUSTOMERS = os.environ.get('LUMI_TEST_CUSTOMERS') == '1'
if RUN_CUSTOMERS:
    code, result = lumi('test', ROOT.parent / 'samples' / 'customers')
    checks = result.get('checks', [])
    check(code == 0 and result.get('ok'), 'customers: lumi test', f'{sum(c["pass"] for c in checks)}/{len(checks)} self-test checks')

# 2a. a $MODE directive is a build error
code, result = lumi('build', ROOT / 'tests' / 'negative' / 'mode-violation')
check(code == 1 and ('ModeApp.pas', 3, 'LUMI0001') in codes_at(result), 'mode directive rejected (LUMI0001)',
      str(sorted(codes_at(result))))

# 2b. every kind of form-file mistake is a build error at its line
code, result = lumi('build', ROOT / 'tests' / 'negative' / 'bad-form')
got = codes_at(result)
expected = {
    ('BadForm.form', 7, 'LUMI1002'),   # Colour: no such property
    ('BadForm.form', 11, 'LUMI1004'),  # Align = alMiddle: no such enum value
    ('BadForm.form', 12, 'LUMI1005'),  # OnClick = CancelClick: no such handler
    ('BadForm.form', 14, 'LUMI1001'),  # TNothing: no such class
    ('BadForm.form', 17, 'LUMI1006'),  # DataSource = NoSuchData: no such component
    ('BadForm.form', 18, 'LUMI1003'),  # Width = "wide": not a number
    ('BadForm.form', 21, 'LUMI1021'),  # OnMouseDown = OkMouseDown: X, Y: Single for Integers
    ('BadForm.form', 3, 'LUMI1012'),   # field Orphan: no such component in the form file
}
# 2b'. a form file of a class its unit does not declare (renamed in one of the two)
renamed_code, renamed = lumi('build', ROOT / 'tests' / 'negative' / 'form-class')
check(renamed_code == 1 and codes_at(renamed) == {('RenamedForm.form', 3, 'LUMI1026')}, 'build: a form of a class its unit does not declare',
      str(sorted(codes_at(renamed))))
# 2c. every kind of style sheet mistake is a build error at its line (BadForm.css)
expected_css = {
    ('BadForm.css', 3, 'LUMI2002'),   # colour: no such property
    ('BadForm.css', 6, 'LUMI2003'),   # border-radius: wide
    ('BadForm.css', 8, 'LUMI2005'),   # #Missing: no such component in the form
    ('BadForm.css', 11, 'LUMI2004'),  # Gadget: no such control type
    ('BadForm.css', 15, 'LUMI2007'),  # var(--nope): undefined
    ('BadForm.css', 17, 'LUMI2006'),  # :wobbly: no such pseudo-class
    ('BadForm.css', 21, 'LUMI2002'),  # colour in a rule of the controls (Button)
    ('BadForm.css', 24, 'LUMI2003'),  # color: notacolor in a rule of the controls (Edit)
    ('BadForm.css', 27, 'LUMI2001'),  # "color red": syntax
}
check(code == 1, 'bad form: build fails')
for item in sorted(expected_css):
    check(item in got, f'bad style sheet: {item[2]} at line {item[1]}')
for item in sorted(expected):
    check(item in got, f'bad form: {item[2]} at line {item[1]}')
check(got <= expected | expected_css, 'bad form: no unexpected diagnostics', str(sorted(got - expected - expected_css)))

# 2b''. a MyBatis mapper in a form file is checked by the build too (LUMI1020): its XML, a statement id twice,
#       a statement that cannot be built, a StatementId the XML does not have
code, result = lumi('build', ROOT / 'tests' / 'negative' / 'bad-mapper')
got = codes_at(result)
expected_mapper = {
    ('MapperForm.form', 13, 'LUMI1020'),  # statement id twice
    ('MapperForm.form', 19, 'LUMI1020'),  # <if test="x =="> cannot be parsed
    ('MapperForm.form', 25, 'LUMI1020'),  # StatementId a.two is not in the XML
}
check(code == 1 and got == expected_mapper, 'bad mapper: LUMI1020 at each broken Mapper, the good one passes',
      str(sorted(got)))

import shutil, tempfile
# 2b'. a package's forms: lumi build checks them too (lumidesign packagecheck loads the package - a package
#      does not run), its forms registered by the package itself; a mistake is a build error at its line
code, result = lumi('build', ROOT / 'tests' / 'package-forms')
schema = TEST_OUT / 'package-forms' / 'formschema.json'
check(code == 0 and result.get('ok') and not result.get('diagnostics') and schema.exists() and
      'TOrderForm' in schema.read_text(encoding='utf-8'), 'package forms: checked, the build passes',
      str(result.get('diagnostics', [])))
bad_package = Path(tempfile.mkdtemp(prefix='package-forms-', dir=TEST_OUT))
for name in ('package-forms.lumiproj', 'OrdersPkg.fpk', 'OrderForm.pas', 'OrderForm.form'):
    shutil.copy(ROOT / 'tests' / 'package-forms' / name, bad_package / name)
form_text = (bad_package / 'OrderForm.form').read_text(encoding='utf-8')
(bad_package / 'OrderForm.form').write_text(form_text.replace('Caption = "Save"', 'Colour = 255')
                                            .replace('OnClick = SaveClick', 'OnClick = NoSuchClick'), encoding='utf-8')
code, result = lumi('build', bad_package)
got = codes_at(result)
check(code == 1 and ('OrderForm.form', 6, 'LUMI1002') in got and ('OrderForm.form', 7, 'LUMI1005') in got,
      'package forms: a mistake is a build error at its line', str(sorted(got)))

# 2b''. a package loaded at run time that uses units of the RTL package the program does not use: they are initialized
#       by the loader, once, and stay so while the program runs
lazy_built = [lumi('build', ROOT / 'tests' / 'lazyunits' / part) for part in ('pkg', 'app')]
if all(result.get('ok') for code, result in lazy_built):
    lazy = subprocess.run([lazy_built[1][1]['output'], lazy_built[0][1]['output']], capture_output=True, timeout=60,
                          creationflags=FLAGS)
    lines = lazy.stdout.decode('utf-8', errors='replace').split('\n')
    lines = [line.strip() for line in lines if line.strip()]
    answer = 'TUnicodeStringBuilder YmVhY29u'
    check(lazy.returncode == 0 and lines == ['loaded ' + answer, 'thread variables 1 2 kept TRUE', 'exit procedure',
                                             'unloaded ' + answer] * 2 + ['done'],
          'loaded package: its units are initialized, its thread variables have their places, its exit procedures run',
          str((lazy.returncode, lines)))
    # a package another loaded one requires, unloaded first: finalized only when that one goes
    user_code, user_built = lumi('build', ROOT / 'tests' / 'lazyunits' / 'user')
    if user_built.get('ok'):
        both = subprocess.run([lazy_built[1][1]['output'], str(ROOT / 'bin' / 'vclgrid.fpl'), user_built['output']],
                              capture_output=True, timeout=60, creationflags=FLAGS)
        lines = [line.strip() for line in both.stdout.decode('utf-8', errors='replace').split('\n') if line.strip()]
        check(both.returncode == 0 and lines == ['user loaded: TGrid registered', 'kept',
              'user unloaded: TGrid registered', 'done'],
              'loaded package: one that another requires stays until that one is unloaded', str((both.returncode, lines)))
    else:
        check(False, 'loaded package: the requiring package builds', str(user_built.get('diagnostics')))
    # a package needs another that is beside it alone: neither with the program nor on the PATH
    top_code, top_built = lumi('build', ROOT / 'tests' / 'lazyunits' / 'beside' / 'top')
    if top_built.get('ok'):
        beside = subprocess.run([lazy_built[1][1]['output'], top_built['output']], capture_output=True, timeout=60,
                                creationflags=FLAGS)
        lines = [line.strip() for line in beside.stdout.decode('utf-8', errors='replace').split('\n') if line.strip()]
        check(beside.returncode == 0 and lines == ['base beside top'] * 2 + ['done'],
              'loaded package: the one it needs is found beside it', str((beside.returncode, lines)))
    else:
        check(False, 'loaded package: the package with one beside it builds', str(top_built.get('diagnostics')))
else:
    check(False, 'loaded package: builds', str([result.get('diagnostics') for code, result in lazy_built]))

# 2b'''. the installation in another folder, with a space and letters of two scripts in its name, no LUMI_TOOLCHAIN:
#        a project with a form builds there (0.3.1's lib named the build PC's folders, and it built nowhere else)
import _winapi
moved = Path(tempfile.mkdtemp(prefix='moved 설치 файл ', dir=TEST_OUT))
links = {name: ROOT / name for name in ('bin', 'lib', 'redist')}
links['toolchain'] = Path(os.environ.get('LUMI_TOOLCHAIN') or
                          (ROOT / 'toolchain' if (ROOT / 'toolchain').exists() else ROOT.parent / 'MoonCompiler' / 'toolchain'))
for name, target in links.items():
    _winapi.CreateJunction(str(target), str(moved / name))
try:
    shutil.copy(ROOT / 'platform.cfg', moved / 'platform.cfg')
    shutil.copytree(ROOT / 'tests' / 'package-forms', moved / 'project')
    env = {key: value for key, value in os.environ.items() if key.upper() != 'LUMI_TOOLCHAIN'}
    env['PATH'] = str(moved / 'bin') + os.pathsep + env['PATH']
    run = subprocess.run([str(moved / 'bin' / 'lumi.exe'), 'build', str(moved / 'project')], capture_output=True, timeout=300,
                         env=env, creationflags=FLAGS)
    check(run.returncode == 0, 'moved installation: a project builds there',
          '' if run.returncode == 0 else run.stdout.decode('utf-8', errors='replace')[-600:])
finally:
    # the links themselves, before anything walks the folder
    for name in links:
        os.rmdir(moved / name)
    shutil.rmtree(moved, ignore_errors=True)
local_paths = [str(path) for path in (ROOT / 'lib' / 'win64').rglob('*.cfg')
               if str(ROOT).lower() in path.read_text(encoding='utf-8', errors='replace').lower()]
check(not local_paths, 'library: no configuration names this folder', ', '.join(local_paths))

# 2d. uses: a missing unit is named by the build (fix addUses), an unused one
#     is reported (fix removeUses), and lumi build --fix applies both
code, result = lumi('build', ROOT / 'tests' / 'negative' / 'uses')
fixes = {(d['line'], d.get('fix', {}).get('addUses')) for d in result.get('diagnostics', [])}
check(code == 1 and (18, 'Vcl.Edit') in fixes and (20, 'Vcl.Edit') in fixes,
      'uses: a missing unit is named, with a fix', str(sorted(fixes, key=str)))
import shutil, tempfile
work = Path(tempfile.mkdtemp(prefix='lumi-uses-', dir=TEST_OUT))
for name in ('uses.lumiproj', 'UsesApp.pas', 'UsesUnit.pas'):
    shutil.copy(ROOT / 'tests' / 'negative' / 'uses' / name, work / name)
run = subprocess.run([str(LUMI), 'build', str(work), '--fix', '--json'], capture_output=True, timeout=900,
                     creationflags=FLAGS)
fixed = json.loads(run.stdout.decode('utf-8', errors='replace').strip().splitlines()[-1])
text = (work / 'UsesUnit.pas').read_text(encoding='utf-8')
uses_clause = text[text.index('\nuses'):].split(';')[0]
check(run.returncode == 0 and fixed.get('ok') and 'Vcl.Edit' in uses_clause and 'Win32.Foundation' not in uses_clause,
      'uses: lumi build --fix adds the missing unit and removes the unused one', str(fixed.get('applied')))
shutil.rmtree(work, ignore_errors=True)

# 2e. unit scopes: "unitScopes": ["Vcl", "Data"] lets uses say Forms, DB
code, result = lumi('build', ROOT / 'tests' / 'scopes')
check(code == 0 and result.get('ok'), 'unit scopes: uses Forms, StdCtrls, Styles, DB',
      str([d['message'] for d in result.get('diagnostics', [])]))

# 2e'. one name for the platform: unit Lumi re-exports it ("uses export"),
#      .lumiproj "uses" gives it to every unit (--project-uses)
code, result = lumi('build', ROOT / 'tests' / 'bundle')
check(code == 0 and result.get('ok') and not result.get('diagnostics'),
      'bundle: uses Lumi and project-wide uses build clean (no unused-unit warning)',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'bundle' / 'BundleApp.exe')], capture_output=True, timeout=60,
                     creationflags=FLAGS)
check(run.stdout.decode().strip() == 'ok TDBGrid 1 TForm', 'bundle: re-exported names and qualified names work',
      run.stdout.decode().strip())
# 2e'''. the database components (package dbsql): TDatabase, TQuery, TTable on SQLite (no server), the driver
#       DLLs from third_party\win64
code, result = lumi('build', ROOT / 'tests' / 'dbsql')
check(code == 0 and result.get('ok'), 'dbsql: the SQLite test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
db_env = dict(os.environ, PATH=str(ROOT / 'third_party' / 'win64') + os.pathsep + os.environ.get('PATH', ''))
run = subprocess.run([str(TEST_OUT / 'dbsql' / 'DbSqlTest.exe')], capture_output=True, timeout=120,
                     creationflags=FLAGS, env=db_env)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 22 and all(line.startswith('ok ') for line in db_lines),
      'dbsql: database, query and table on SQLite', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-a. the command timeout (CommandTimeoutMs) against stand-in servers the test runs itself, which stop answering:
#       PostgreSQL and MySQL (no database needed, the driver DLLs from third_party\win64)
code, result = lumi('build', ROOT / 'tests' / 'dbtimeout')
check(code == 0 and result.get('ok'), 'dbtimeout: the command timeout test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'dbtimeout' / 'DbTimeoutTest.exe')], capture_output=True, timeout=180,
                     creationflags=FLAGS, env=db_env)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 30 and all(line.startswith('ok ') for line in db_lines),
      'dbtimeout: a statement the server does not answer ends at the limit', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-a2. passwords stay out of a failed connection's error: the function that hides them (Data.Sql.Redact) and each
#       driver's failure on a closed port or an address it cannot read (no database needed; SQL Server's and ODBC's
#       closed-port cases only with LUMI_TEST_TDS=1)
code, result = lumi('build', ROOT / 'tests' / 'dbredact')
check(code == 0 and result.get('ok'), 'dbredact: the connection error test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'dbredact' / 'DbRedactTest.exe')], capture_output=True, timeout=300,
                     creationflags=FLAGS, env=db_env)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 80 and all(line.startswith('ok ') for line in db_lines),
      'dbredact: a failed connection does not name the password', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-a3. the MySQL driver's TLS settings (sslmode, ssl, sslverify, sslca) against stand-in servers the test runs
#       itself, with and without CLIENT_SSL: where TLS is required (the default) and the server has none, nothing is
#       sent; an unencrypted connection of sslmode=prefer is a warning in the log, once for a server. SQL Server: the
#       encryption the ODBC driver asks for (skipped without Microsoft's)
code, result = lumi('build', ROOT / 'tests' / 'dbtls')
check(code == 0 and result.get('ok'), 'dbtls: the MySQL TLS test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'dbtls' / 'DbTlsTest.exe')], capture_output=True, timeout=300,
                     creationflags=FLAGS, env=db_env)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 96 and all(line.startswith('ok ') for line in db_lines),
      'dbtls: TLS required and a server without it: no login is sent', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-a4. the connection window of a TDatabase against the same stand-in servers, on a desktop of its own: the options as
#       the drivers take them, nothing written that was not, and a failure over TLS put right with the keyboard
code, result = lumi('build', ROOT / 'tests' / 'dbdesign')
check(code == 0 and result.get('ok'), 'dbdesign: the connection window test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([sys.executable, '-I', '-X', 'utf8', str(ROOT / 'tests' / 'dbdesign' / 'run.py')],
                     capture_output=True, timeout=300, creationflags=FLAGS)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 70 and all(line.startswith('ok ') for line in db_lines),
      'dbdesign: the connection window', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-a4. number parameters: the type and the digits each driver sends (MySQL, PostgreSQL, and SQL Server where
#       Microsoft's ODBC driver is installed), against stand-in servers; a result whose type the server changes at
#       its execution; Oracle's NUMBER bytes; a fraction that comes to an integer field
code, result = lumi('build', ROOT / 'tests' / 'dbnumbers')
check(code == 0 and result.get('ok'), 'dbnumbers: the number parameter test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'dbnumbers' / 'DbNumbersTest.exe')], capture_output=True, timeout=300,
                     creationflags=FLAGS, env=db_env)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 130 and all(line.startswith('ok ') for line in db_lines),
      'dbnumbers: numbers reach the server as numbers', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-a5. a Commit that does not raise has saved the whole transaction: SQLite, and PostgreSQL, MySQL and SQL Server
#       against stand-in servers the test runs itself, which roll back as the real ones do when a statement fails
#       (SQL Server's part needs Microsoft's ODBC driver and is skipped without one)
code, result = lumi('build', ROOT / 'tests' / 'dbcommit')
check(code == 0 and result.get('ok'), 'dbcommit: the transaction test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'dbcommit' / 'DbCommitTest.exe')], capture_output=True, timeout=300,
                     creationflags=FLAGS, env=db_env)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 140 and all(line.startswith('ok ') for line in db_lines),
      'dbcommit: Commit raises when the server has rolled back', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-a6. how the Oracle driver reads rows (many with one call, a memory limit, Interrupt, the time limit): the test
#       takes the place of Oracle's client itself, so neither a client nor a server is needed
code, result = lumi('build', ROOT / 'tests' / 'dboracle')
check(code == 0 and result.get('ok'), 'dboracle: the Oracle row reading test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'dboracle' / 'DbOracleTest.exe')], capture_output=True, timeout=180,
                     creationflags=FLAGS, env=db_env)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 40 and all(line.startswith('ok ') for line in db_lines),
      'dboracle: rows are read ahead, and still end when told', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-a7. the Firebird driver: here only what needs neither client nor server (addresses, SQL, a missing client). With
#       the arguments its source tells, the same program checks the rest against a server
code, result = lumi('build', ROOT / 'tests' / 'dbfirebird')
check(code == 0 and result.get('ok'), 'dbfirebird: the Firebird test builds',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'dbfirebird' / 'DbFirebirdTest.exe')], capture_output=True, timeout=60,
                     creationflags=FLAGS, env=db_env)
db_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(db_lines) >= 16 and all(line.startswith('ok ') for line in db_lines),
      'dbfirebird: addresses, SQL and a missing client', '\n'.join(line for line in db_lines if not line.startswith('ok ')))
# 2e'''-b. lumi sqlmapper: the 2-way .sql files of a folder as the mapper XML (namespace = folder, id = file)
sql_xml = TEST_OUT / 'shop.mapper.xml'
run = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'sqlmapper', str(ROOT / 'tests' / 'dbsql' / 'sql' / 'shop'), str(sql_xml)],
                     capture_output=True, timeout=60, creationflags=FLAGS)
code = run.returncode
sql_text = sql_xml.read_text(encoding='utf-8') if sql_xml.exists() else ''
check(code == 0 and '<mapper namespace="shop">' in sql_text and '<foreach collection="ids"' in sql_text and '#{city,javaType=String}' in sql_text,
      'lumi sqlmapper: .sql files to mapper XML', sql_text[:200])
# 2e''''. the native ports from SC: hash (NIST/RFC vectors, CPU paths), crypt (Ed25519, SecretBox, Argon2,
#       PBKDF2), compress (every codec and archive format over lumicompress.dll), the XLSX engine, the XLSX
#       report engine, the old .xls reader and the band reports' engine. Each prints 'ok <name>' / 'FAIL <name>' per check
for native_dir, native_exe, native_name in [('rtl/hash', 'HashCheck.exe', 'hash'),
                                            ('rtl/crypt', 'CryptCheck.exe', 'crypt'),
                                            ('rtl/compress', 'CompressCheck.exe', 'compress'),
                                            ('rtl/ripgrep', 'RipGrepCheck.exe', 'ripgrep'),
                                            ('rtl/audio', 'AudioCheck.exe', 'audio'),
                                            ('rtl/json', 'JsonCheck.exe', 'json'),
                                            ('rtl/threading', 'ThreadingCheck.exe', 'threading'),
                                            ('rtl/inifiles', 'IniCheck.exe', 'inifiles'),
                                            ('rtl/timezones', 'TimeZoneCheck.exe', 'timezones'),
                                            ('rtl/xlsx/engine', 'XlsxEngineCheck.exe', 'xlsx engine'),
                                            ('rtl/xlsx/xlreport', 'XlReportCheck.exe', 'xlsx report'),
                                            ('rtl/xlsx/xls', 'XlsBookCheck.exe', 'xls reader'),
                                            ('report/engine', 'ReportCheck.exe', 'report engine')]:
    native_root = ROOT / 'tests' / native_dir
    code, result = lumi('build', native_root)
    check(code == 0 and result.get('ok'), native_name + ': the test builds',
          '' if code == 0 and result.get('ok') else str([d['message'] for d in result.get('diagnostics', [])]))
    run = subprocess.run([str(TEST_OUT / native_dir / native_exe)], capture_output=True, timeout=300,
                         creationflags=FLAGS, cwd=str(native_root))
    native_lines = run.stdout.decode('utf-8', 'replace').splitlines()
    native_ok = [line for line in native_lines if line.startswith('ok ')]
    native_bad = [line for line in native_lines if line.startswith('FAIL')]
    check(run.returncode == 0 and native_ok and not native_bad,
          '%s: %d checks' % (native_name, len(native_ok)), '\n'.join(native_bad) or str(run.returncode))
# 2e'''-c. the RTL checks with their own runners (System.Math accuracy and properties at -O1 and -O3,
#       System.Xml against SC's cases, the string/number/char helpers against Delphi's output, the RTL
#       semantic checks taken from MoonCompiler's RTL-test), the user's manual (lumi manual), lumi lint, an application in
#       packages of its own and the LumiTests projects of the JSON and REST datasets
for script, name, marker in [('rtl/math/run_math.py', 'math', 'MATH SUITE OK'), ('rtl/floattext/run_floattext.py', 'float text', 'FLOAT TEXT OK'),
                             ('rtl/xml/run_xml.py', 'xml', 'XML OK'),
                             ('rtl/helpers/run_helpers.py', 'helpers', 'HELPER COMPARE OK'),
                             ('rtl/netencoding/run_netencoding.py', 'netencoding', 'NETENCODING COMPARE OK'),
                             ('rtl/semantic/run.py', 'rtl semantic', 'RTL SEMANTIC OK'),
                             ('rtl/poolexit/run_poolexit.py', 'pool exit', 'POOL EXIT OK'),
                             ('run_manual.py', 'manual', 'MANUAL OK'), ('run_lint.py', 'lint', 'LINT OK'),
                             ('run_uses.py', 'uses', 'USES OK'), ('run_terms.py', 'terms', 'TERMS OK'), ('run_phrases.py', 'phrases', 'PHRASES OK'), ('run_origin.py', 'origin', 'ORIGIN OK'), ('run_ci_run.py', 'ci run', 'CI RUN OK'), ('run_templates.py', 'templates', 'TEMPLATES OK'), ('run_add.py', 'add', 'ADD OK'), ('run_project_tools.py', 'project tools', 'PROJECT TOOLS OK'),
                             ('run_format.py', 'format', 'FORMAT OK'), ('run_arguments.py', 'arguments', 'ARGUMENTS OK'),
                             ('run_testlimit.py', 'test limit', 'TEST LIMIT OK'),
                             ('run_unittests.py', 'unit tests', 'UNIT TESTS OK'),
                             ('run_testset.py', 'test set', 'TEST SET OK'),
                             ('run_apppackages.py', 'app packages', 'APP PACKAGES OK'),
                             ('run_hinstance.py', 'hinstance', 'HINSTANCE OK'),
                             ('run_library.py', 'library', 'LIBRARY OK'),
                             ('run_linuxtarget.py', 'linux target', 'LINUX TARGET OK'),
                             ('run_packagefiles.py', 'package files', 'PACKAGE FILES OK'),
                             ('run_deployment.py', 'deployment', 'DEPLOYMENT OK'),
                             ('run_formbases.py', 'form bases', 'FORM BASES OK'),
                             ('run_formpaths.py', 'form paths', 'FORM PATHS OK'),
                             ('run_formcheck.py', 'form check', 'FORM CHECK OK'),
                             ('run_namedunits.py', 'named units', 'NAMED UNITS OK'),
                             ('run_goneunits.py', 'units whose source is gone', 'GONE UNITS OK'),
                             ('run_launcherunits.py', 'launcher units', 'LAUNCHER UNITS OK'),
                             ('installer/filetypes.py', 'installer file types', 'FILE TYPES OK'),
                             ('net/client/run_client.py', 'lumi client', 'CLIENT OK'),
                             ('net/ending/ending.py', 'net ending', 'NET ENDING OK'),
                             ('net/ending/unload.py', 'net unload', 'NET UNLOAD OK')]:
    run = subprocess.run([sys.executable, '-I', str(ROOT / 'tests' / script)], capture_output=True, timeout=900,
                         creationflags=FLAGS)
    script_out = run.stdout.decode('utf-8', 'replace')
    check(run.returncode == 0 and marker in script_out, name + ': ' + marker, script_out[-600:])
for project in ['ai', 'testing/attributes', 'testing/windows', 'testing/insight', 'net/adopt', 'net/bodybegin', 'net/pipe', 'net/params', 'net/serverunits', 'net/conformance', 'net/phonelink', 'system/objectjson', 'system/decimals', 'system/mathexpr', 'system/barcodereader', 'system/serialport', 'system/barcodechannel', 'system/monitoring', 'system/speech', 'system/urlprotocol', 'system/fileassoc', 'system/settinglists', 'system/virtualfiles', 'sheet', 'rtl/storedfloats', 'rtl/logrelay', 'rtl/imagefiles', 'db/jsondataset', 'db/decimalfields', 'db/memdataset', 'db/restdataset', 'win32/names', 'tools/places', 'rtl/global', 'rtl/callstack', 'rtl/maskutils', 'rtl/markdown', 'rtl/hangul', 'rtl/currency', 'rtl/zip', 'rtl/variantrange', 'rtl/rttiinvoke', 'rtl/utilities', 'rtl/dialogowner', 'script/quickjsbridge', 'script/quickjsengine', 'script/websocket', 'script/formscript',
                'vcl/cssbridge', 'vcl/hint', 'vcl/canvaspaint', 'vcl/toast', 'vcl/fontcombo', 'vcl/controls', 'vcl/stdactions', 'vcl/fluent', 'vcl/webviewfreed', 'vcl/pdfprint', 'vcl/mdi', 'vcl/htmltext', 'vcl/aichat',
                'vcl/photos', 'vcl/imagebox', 'vcl/slideshow', 'vcl/systemicons', 'vcl/wizard', 'vcl/about', 'vcl/edits', 'vcl/drag', 'vcl/fields', 'vcl/formloaded', 'vcl/hotkeys', 'vcl/blobviewer', 'vcl/numberedit', 'vcl/ipedit', 'vcl/keyboard', 'vcl/dialogtimeout', 'vcl/memtable', 'vcl/svg', 'vcl/combomenu', 'vcl/barcodereader', 'vcl/barcodescanner', 'vcl/itemsjson', 'vcl/verticalgrid', 'vcl/dbgridevents', 'vcl/gridrows', 'chart/base', 'chart/render',
                'report/screen']:
    run = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'tests', str(ROOT / 'tests' / project)], capture_output=True,
                         timeout=600, creationflags=FLAGS)
    tests_out = run.stdout.decode('utf-8', 'replace')
    # the failed tests by name: warnings printed after them would push them out of the end
    failed = [line for line in tests_out.splitlines() if ' error ' in line]
    check(run.returncode == 0 and 'tests: ok' in tests_out, project + ': LumiTests',
          '\n'.join(failed[:20]) or tests_out[-600:])
# 2e'''. lumimysql loads MySQL's authentication plugins from beside libmariadb.dll, PATH emptied of other copies
run = subprocess.run([sys.executable, '-I', str(ROOT / 'tests' / 'db' / 'mysql_plugin_dir.py')], capture_output=True,
                     timeout=120, creationflags=FLAGS)
plugin_line = run.stdout.decode('utf-8', 'replace').strip()
check(run.returncode == 0, 'mysql: authentication plugins beside libmariadb.dll', plugin_line)
# 2e'''. lumiodbc's connection strings: SQL Server encrypted by default with each of Microsoft's drivers, nothing added for
#       a DSN or another database's driver (skipped without Visual Studio)
run = subprocess.run([sys.executable, '-I', str(ROOT / 'tests' / 'db' / 'odbc_connection_string.py')], capture_output=True,
                     timeout=600, creationflags=FLAGS)
odbc_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and odbc_lines and all(line.startswith('ok ') for line in odbc_lines),
      'odbc: SQL Server connections are encrypted by default', '\n'.join(line for line in odbc_lines if not line.startswith('ok ')))
# 2e'''. UI Automation: every pattern a control advertises is implemented (tools/uia/check_patterns.py)
run = subprocess.run([sys.executable, '-I', '-X', 'utf8', str(ROOT / 'tools' / 'uia' / 'check_patterns.py')],
                     capture_output=True, timeout=120, creationflags=FLAGS)
check(run.returncode == 0, 'uia: advertised patterns are implemented',
      run.stdout.decode('utf-8', 'replace').strip())
# 2e''. form file syntax: every value kind loads, malformed text gives its code
code, result = lumi('build', ROOT / 'tests' / 'formfile')
check(code == 0 and result.get('ok') and not result.get('diagnostics'), 'form file: test form builds and checks clean',
      str([d['message'] for d in result.get('diagnostics', [])]))
run = subprocess.run([str(TEST_OUT / 'formfile' / 'FormFileApp.exe')], capture_output=True, timeout=60,
                     creationflags=FLAGS)
lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(len(lines) == 31 and all(line.startswith('ok') for line in lines), 'form file: every value kind and diagnostic',
      '; '.join(line for line in lines if not line.startswith('ok')) or str(len(lines)))
# 2e''''. a frameless form's size from its form file is its content's size (the caption bar is added on top)
code, result = lumi('build', ROOT / 'tests' / 'framelesssize')
check(code == 0 and result.get('ok'), 'frameless size: test builds', str(result.get('diagnostics', ''))[:300])
frameless_report = TEST_OUT / 'framelesssize' / 'report.txt'
run = subprocess.run([str(TEST_OUT / 'framelesssize' / 'FramelessSizeApp.exe'), str(frameless_report)],
                     capture_output=True, timeout=60, creationflags=FLAGS)
lines = frameless_report.read_text(encoding='utf-8').splitlines() if frameless_report.exists() else []
check(len(lines) == 9 and all(line.startswith('ok') for line in lines), 'frameless size: caption bar added to the file size',
      '; '.join(line for line in lines if not line.startswith('ok')) or str(run.returncode))
# 2e''''*. the caption bar's icon pressed with window messages: a press shows the system menu, a second press closes
#           the window and the program ends (tests/captionicon/run.py, on a desktop of its own)
code, result = lumi('build', ROOT / 'tests' / 'captionicon')
check(code == 0 and result.get('ok'), 'caption icon: test builds', str(result.get('diagnostics', ''))[:300])
run = subprocess.run([sys.executable, '-I', '-X', 'utf8', str(ROOT / 'tests' / 'captionicon' / 'run.py')],
                     capture_output=True, timeout=180, creationflags=FLAGS)
lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0 and len(lines) == 17 and all(line.startswith('ok') for line in lines),
      'caption icon: the menu on a press, closing on the second',
      '; '.join(line for line in lines if not line.startswith('ok')) or str(run.returncode))
# 2e''''+. the ribbon: groups shrink from the right one at a time (or by ShrinkPriority), keytips to an item and to a
#           dialog launcher, the minimized height, the quick access tool bar, colors from 'ribbon.*' tokens
code, result = lumi('build', ROOT / 'tests' / 'ribbon')
check(code == 0 and result.get('ok'), 'ribbon: test builds', str(result.get('diagnostics', ''))[:300])
ribbon_report = TEST_OUT / 'ribbon' / 'report.txt'
ribbon_report.unlink(missing_ok=True)
run = subprocess.run([str(TEST_OUT / 'ribbon' / 'RibbonApp.exe'), str(ribbon_report)],
                     capture_output=True, timeout=60, creationflags=FLAGS)
lines = ribbon_report.read_text(encoding='utf-8').splitlines() if ribbon_report.exists() else []
check(len(lines) == 39 and all(line.startswith('ok') for line in lines), 'ribbon: shrinking, keytips, quick access, colors',
      '; '.join(line for line in lines if not line.startswith('ok')) or str(run.returncode))
# 2e''''-. the form manager: a business package (.fpl) opened by name, unloaded when its last form is gone, with a
#            hook before it is loaded (version control point)
code, result = lumi('build', ROOT / 'tests' / 'modulemanager' / 'pkg')
check(code == 0 and result.get('ok'), 'form manager: the business package builds', str(result.get('diagnostics', ''))[:300])
code, result = lumi('build', ROOT / 'tests' / 'modulemanager')
check(code == 0 and result.get('ok'), 'form manager: the host builds (runtime packages)', str(result.get('diagnostics', ''))[:300])
manager_report = TEST_OUT / 'modulemanager' / 'report.txt'
manager_report.unlink(missing_ok=True)
manager_env = dict(os.environ, PATH=str(ROOT / 'bin') + os.pathsep + os.environ.get('PATH', ''))
run = subprocess.run([str(TEST_OUT / 'modulemanager' / 'ModuleManagerApp.exe'),
                      str(TEST_OUT / 'modulemanager' / 'pkg'), str(manager_report)],
                     capture_output=True, timeout=90, creationflags=FLAGS, env=manager_env)
lines = manager_report.read_text(encoding='utf-8').splitlines() if manager_report.exists() else []
check(len(lines) == 16 and all(line.startswith('ok') for line in lines), 'form manager: .fpl, unload at zero forms, before-load hook',
      '; '.join(line for line in lines if not line.startswith('ok')) or str(run.returncode))
# 2e'''''-. menu actions: what a click does - a package's form, a built-in form, the built-in browser (with a login
#            handler), a custom handler. Needs the form manager's test package, built above.
code, result = lumi('build', ROOT / 'tests' / 'menuactions')
check(code == 0 and result.get('ok'), 'menu actions: the host builds (runtime packages)', str(result.get('diagnostics', ''))[:300])
actions_report = TEST_OUT / 'menuactions' / 'report.txt'
actions_report.unlink(missing_ok=True)
run = subprocess.run([str(TEST_OUT / 'menuactions' / 'MenuActionsApp.exe'),
                      str(TEST_OUT / 'modulemanager' / 'pkg'), str(actions_report)],
                     capture_output=True, timeout=120, creationflags=FLAGS, env=manager_env)
lines = actions_report.read_text(encoding='utf-8').splitlines() if actions_report.exists() else []
check(len(lines) == 30 and all(line.startswith('ok') for line in lines), 'menu actions: package, built-in form, url + login, custom',
      '; '.join(line for line in lines if not line.startswith('ok')) or str(run.returncode))
# 2e'''''-. the menu manager: JSON in, menu bar / tool bar / side menu filled, the menu info handed on when clicked
code, result = lumi('build', ROOT / 'tests' / 'menumanager')
check(code == 0 and result.get('ok'), 'menu manager: test builds', str(result.get('diagnostics', ''))[:300])
menu_report = TEST_OUT / 'menumanager' / 'report.txt'
run = subprocess.run([str(TEST_OUT / 'menumanager' / 'MenuManagerApp.exe'), str(menu_report)],
                     capture_output=True, timeout=60, creationflags=FLAGS)
lines = menu_report.read_text(encoding='utf-8').splitlines() if menu_report.exists() else []
check(len(lines) == 32 and all(line.startswith('ok') for line in lines), 'menu manager: JSON, bars, click info',
      '; '.join(line for line in lines if not line.startswith('ok')) or str(run.returncode))
# 2e''''. lumi form schema with a class named: what its properties are for, from the sources' comments - of the class, of
#         an ancestor (Left), from an include file (Margins); without the notes for those who work on the control
run = subprocess.run([str(LUMI), 'form', 'schema', 'TButton', 'TMargins'], capture_output=True, timeout=60, creationflags=FLAGS)
described = json.loads(run.stdout.decode('utf-8'))['classes'] if run.returncode == 0 else {}
button = {prop['name']: prop.get('description', '') for prop in described.get('TButton', {}).get('props', [])}
missing = [name for name, text in button.items() if not text]
check(button and not missing and described['TButton'].get('description') and described['TMargins']['props'][0].get('description') and
      not any('<b>' in text or '<see' in text or '주의:' in text for text in button.values()),
      'form schema: a named class is described', ', '.join(missing) or run.stdout.decode('utf-8', 'replace')[:300])
# 2e'''''. completion in form files: the language server reads out\formschema.json (written by the form check)
check((TEST_OUT / 'formfile' / 'formschema.json').exists(), 'form schema: written by the form check', '')
completion_server = subprocess.Popen([str(LSP)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, creationflags=FLAGS)
def completion_send(message):
    body = json.dumps(message).encode('utf-8')
    completion_server.stdin.write(b'Content-Length: %d\r\n\r\n' % len(body) + body)
    completion_server.stdin.flush()
def completion_reply(request_id):
    while True:
        length = 0
        while True:
            line = completion_server.stdout.readline()
            if line in (b'\r\n', b''):
                break
            if line.lower().startswith(b'content-length'):
                length = int(line.split(b':')[1])
        message = json.loads(completion_server.stdout.read(length))
        if message.get('id') == request_id:
            return message
completion_send({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {}})
check('completionProvider' in completion_reply(1)['result']['capabilities'], 'lsp: offers completion', '')
completion_uri = 'file:///' + str(ROOT / 'tests' / 'formfile' / 'Derived.form').replace('\\', '/')
def complete_at(text, request_id):
    '''the labels offered at the end of text (the cursor is where text stops)'''
    lines = text.split('\n')
    completion_send({'jsonrpc': '2.0', 'method': 'textDocument/didChange',
                     'params': {'textDocument': {'uri': completion_uri}, 'contentChanges': [{'text': text + '\n}\n'}]}})
    completion_send({'jsonrpc': '2.0', 'id': request_id, 'method': 'textDocument/completion',
                     'params': {'textDocument': {'uri': completion_uri},
                                'position': {'line': len(lines) - 1, 'character': len(lines[-1])}}})
    return [item['label'] for item in completion_reply(request_id)['result']['items']]
head = 'format 1\n\nform Derived: TTestDerived extends TTestRoot {\n'
labels = complete_at(head + '  inherited First {\n    ', 2)
check({'Count', 'Mode', 'OnPing', 'Bounds', 'Picture'} <= set(labels) and 'Name' not in labels,
      'lsp: properties of an inherited block (its class from the form\'s fields)', str(labels))
labels = complete_at(head + '  Extra: TTestThing {\n    Mode = ', 3)
check(labels == ['tmSlow', 'tmFast'], 'lsp: enumeration values after =', str(labels))
labels = complete_at(head + '  Extra: TTestThing {\n    Options = [toOne, ', 4)
check(labels == ['toOne', 'toTwo', 'toThree'], 'lsp: set members inside [ ]', str(labels))
labels = complete_at(head + '  Extra: TTestThing {\n    Inner = {\n      ', 5)
check(set(labels) == {'X', 'Y'}, 'lsp: properties of a nested object', str(labels))
labels = complete_at(head + '  Extra: TTestThing {\n    Text = "a { b"\n    Flag = ', 6)
check(labels == ['true', 'false'], 'lsp: braces in strings do not open blocks', str(labels))
labels = complete_at(head + '  Another: ', 7)
check('TTestThing' in labels and 'TTestDerived' not in labels, 'lsp: component classes after a name', str(labels))
def definition_at(path, line, character, request_id):
    uri = 'file:///' + str(path).replace('\\', '/')
    completion_send({'jsonrpc': '2.0', 'method': 'textDocument/didOpen',
                     'params': {'textDocument': {'uri': uri, 'text': path.read_text(encoding='utf-8')}}})
    completion_send({'jsonrpc': '2.0', 'id': request_id, 'method': 'textDocument/definition',
                     'params': {'textDocument': {'uri': uri}, 'position': {'line': line, 'character': character}}})
    return completion_reply(request_id)['result']
test_form = ROOT / 'tests' / 'formfile' / 'Test.form'
test_lines = test_form.read_text(encoding='utf-8').splitlines()
event_line = next(i for i, l in enumerate(test_lines) if 'OnPing = Pinged' in l)
target = definition_at(test_form, event_line, test_lines[event_line].index('Pinged') + 2, 9)
unit_lines = (ROOT / 'tests' / 'formfile' / 'FormFileApp.pas').read_text(encoding='utf-8').splitlines()
check(target and target['uri'].endswith('FormFileApp.pas') and 'TTestRoot.Pinged' in unit_lines[target['range']['start']['line']],
      'lsp: an event goes to its handler in the unit', str(target))
link_line = next(i for i, l in enumerate(test_lines) if 'Link = Second' in l)
target = definition_at(test_form, link_line, test_lines[link_line].index('Second') + 1, 10)
check(target and test_lines[target['range']['start']['line']].strip().startswith('Second: TTestThing'),
      'lsp: a reference goes to the component in the form file', str(target))
completion_send({'jsonrpc': '2.0', 'id': 8, 'method': 'shutdown'})
completion_reply(8)
completion_send({'jsonrpc': '2.0', 'method': 'exit'})
completion_server.wait(timeout=10)
# 2e''''''. styles from code: :checked / :selected, custom properties read by code, the style listener
code, result = lumi('build', ROOT / 'tests' / 'styles')
run = subprocess.run([str(TEST_OUT / 'styles' / 'StylesApp.exe')], capture_output=True, timeout=60, creationflags=FLAGS)
style_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(code == 0 and run.returncode == 0 and len(style_lines) == 20 and all(line.startswith('ok') for line in style_lines),
      'styles: states, variables and the listener', '; '.join(line for line in style_lines if not line.startswith('ok')) or str(len(style_lines)))
# 2e'''''''. the form designer: select, drag on the grid, resize, keys, add, delete, inherited kept; one move, one line
code, result = lumi('build', ROOT / 'tests' / 'designer')
check(code == 0 and result.get('ok') and not result.get('diagnostics'), 'designer: builds', str([d['message'] for d in result.get('diagnostics', [])]))
designer_report = Path(tempfile.mkdtemp(prefix='designer-', dir=TEST_OUT)) / 'report.txt'
run = subprocess.run([str(TEST_OUT / 'designer' / 'DesignerApp.exe'), str(designer_report)], timeout=120, creationflags=FLAGS)
designer_lines = designer_report.read_text(encoding='utf-8-sig').splitlines() if designer_report.exists() else []
check(run.returncode == 0 and len(designer_lines) == 36 and all(line.startswith('ok') for line in designer_lines),
      'designer: editing a form, saving it', '; '.join(l for l in designer_lines if not l.startswith('ok')) or 'exit %d, %d lines' % (run.returncode, len(designer_lines)))
# 2e''''''''. a component the designer added: the build reports the missing field with its fix, --fix adds
#   the field to the form class and the type's unit to uses
import shutil
field_work = Path(tempfile.mkdtemp(prefix='field-fix-', dir=TEST_OUT)) / 'designer'
shutil.copytree(ROOT / 'tests' / 'designer', field_work, ignore=shutil.ignore_patterns('out'))
design_form = field_work / 'DesignForm.form'
design_text = design_form.read_text(encoding='utf-8').rstrip()
assert design_text.endswith('}')
design_form.write_text(design_text[:-1] + '  Grid1: TGrid {\n    Bounds = (16, 90, 300, 80)\n  }\n}\n', encoding='utf-8', newline='\n')
code, result = lumi('build', field_work)
fixes = [d.get('fix') for d in result.get('diagnostics', []) if d.get('code') in ('LUMI1001', 'LUMI1012')]
check(code != 0 and fixes == [{'addField': 'Grid1', 'type': 'TGrid', 'unit': 'Vcl.Grid', 'class': 'TDesignForm'}],
      'field fix: an unknown class names the unit to add (the program does not link it yet)', str(fixes))
run = subprocess.run([str(LUMI), 'build', str(field_work), '--fix', '--json'], capture_output=True, timeout=900, creationflags=FLAGS)
unit_text = (field_work / 'DesignForms.pas').read_text(encoding='utf-8')
check(run.returncode == 0 and 'Grid1: TGrid;' in unit_text and 'Vcl.Grid' in unit_text,
      'field fix: --fix adds the unit, then the field (LUMI1012 carries it), the build passes', run.stdout.decode('utf-8', 'replace')[-300:])
# commands: register, run with JSON, results, titles, shortcuts, owners, the list
code, result = lumi('build', ROOT / 'tests' / 'commands')
run = subprocess.run([str(TEST_OUT / 'commands' / 'CommandsApp.exe')], capture_output=True, timeout=60, creationflags=FLAGS)
command_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(code == 0 and run.returncode == 0 and len(command_lines) == 17 and all(l.startswith('ok') for l in command_lines),
      'commands: the registry', '; '.join(l for l in command_lines if not l.startswith('ok')) or str(len(command_lines)))
# commands for other programs: JSON-RPC over a named pipe, local HTTP, standard input and output; lumi ide
import time
import urllib.error
import urllib.request
code, result = lumi('build', ROOT / 'tests' / 'commandserver')
server = subprocess.Popen([str(TEST_OUT / 'commandserver' / 'CommandServerApp.exe'), '--stdio'],
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, creationflags=FLAGS)
instance_file = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'test' / f'{server.pid}.json'
for _ in range(100):
    if instance_file.exists():
        break
    time.sleep(0.1)
instance = json.loads(instance_file.read_text(encoding='utf-8')) if instance_file.exists() else {}
check(code == 0 and bool(instance.get('pipe')) and instance.get('http', 0) > 0, 'command server: the instance file', str(instance))
def pipe_call(message):
    with open(instance['pipe'], 'r+b', buffering=0) as pipe:
        pipe.write((json.dumps(message) + '\n').encode('utf-8'))
        return json.loads(pipe.read(65536))
listed = pipe_call({'jsonrpc': '2.0', 'id': 1, 'method': 'ide/commands'})
check('test.add' in [c['id'] for c in listed.get('result', [])], 'command server: the pipe lists the commands', '')
added = pipe_call({'jsonrpc': '2.0', 'id': 2, 'method': 'ide/call', 'params': {'command': 'test.add', 'args': {'a': 2, 'b': 40}}})
check(added.get('result') == 42 and added.get('id') == 2, 'command server: a call through the pipe', str(added))
failed = pipe_call({'jsonrpc': '2.0', 'id': 3, 'method': 'ide/call', 'params': {'command': 'test.fail'}})
check(failed.get('error', {}).get('code') == -32000 and 'on purpose' in failed['error']['message'], 'command server: a failing command is an error', str(failed))
body = json.dumps({'jsonrpc': '2.0', 'id': 4, 'method': 'ide/call', 'params': {'command': 'test.caption', 'args': {'text': '한글 제목'}}}).encode()
def http_call(headers):
    request = urllib.request.Request(f"http://127.0.0.1:{instance['http']}/rpc", data=body, method='POST', headers=headers)
    try:
        return urllib.request.urlopen(request, timeout=10).read().decode('utf-8')
    except urllib.error.HTTPError as refused:
        return refused.code
token = {'Authorization': 'Bearer ' + instance.get('token', '')}
http_answer = json.loads(http_call(token))
refusals = [http_call({}), http_call({'Authorization': 'Bearer wrong'}), http_call({**token, 'Origin': 'https://example.org'})]
check(refusals == [401, 401, 403], 'command server: HTTP needs the token and refuses web pages', str(refusals))
check(http_answer.get('result') == '한글 제목', 'command server: local HTTP, Korean whole', ascii(http_answer))
run = subprocess.run([str(LUMI), 'ide', 'call', 'test.add', 'a=5', 'b=6', '--kind', 'test'], capture_output=True, timeout=60, creationflags=FLAGS)
check(run.returncode == 0 and run.stdout.decode().strip() == '11', 'command server: lumi ide call', run.stdout.decode() + run.stderr.decode())
run = subprocess.run([str(LUMI), 'ide', 'call', 'test.fail', '--kind', 'test'], capture_output=True, timeout=60, creationflags=FLAGS)
check(run.returncode == 1 and 'on purpose' in run.stderr.decode(), 'command server: lumi ide call reports a failure', run.stderr.decode())
server.stdin.write((json.dumps({'jsonrpc': '2.0', 'id': 5, 'method': 'ide/call', 'params': {'command': 'test.add', 'args': {'a': 1, 'b': 1}}}) + '\n').encode())
server.stdin.flush()
check(json.loads(server.stdout.readline()).get('result') == 2, 'command server: standard input and output', '')
server.stdin.write((json.dumps({'jsonrpc': '2.0', 'id': 6, 'method': 'ide/call', 'params': {'command': 'test.quit'}}) + '\n').encode())
server.stdin.flush()
server.stdout.readline()
check(server.wait(timeout=20) == 0 and not instance_file.exists(), 'command server: quits, its instance file gone', '')
# plugins (Ide.ToolsApi): a library gets IIdeServices and adds commands, a menu item, a message; unloaded, they go
import tempfile
plugin_out = Path(tempfile.mkdtemp(prefix='plugin-', dir=TEST_OUT))
plugin_flags = ['@' + str(ROOT / 'platform.cfg')]
build = subprocess.run([str(Path(os.environ.get('LUMI_TOOLCHAIN') or ROOT.parent / 'MoonCompiler' / 'toolchain') / 'bin' / 'x86_64-win64' / 'fpc.exe'), *plugin_flags, '-Fu' + str(ROOT / 'source' / 'vcl'), '-Fu' + str(ROOT / 'source' / 'ToolsAPI'),
                        f'-FE{plugin_out}', f'-FU{plugin_out}', str(ROOT / 'tests' / 'toolsapi' / 'plugin' / 'HelloPlugin.pas')],
                       capture_output=True, timeout=600, creationflags=FLAGS)
code, result = lumi('build', ROOT / 'tests' / 'toolsapi' / 'host')
run = subprocess.run([str(TEST_OUT / 'toolsapi' / 'host' / 'PluginHost.exe'), str(plugin_out / 'HelloPlugin.dll')],
                     capture_output=True, timeout=60, creationflags=FLAGS)
plugin_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(build.returncode == 0 and code == 0 and run.returncode == 0 and len(plugin_lines) == 15 and all(l.startswith('ok') for l in plugin_lines),
      'plugins: load, commands, menu, message, call back, failure, unload', '; '.join(l for l in plugin_lines if not l.startswith('ok')) or build.stdout.decode('utf-8', 'replace')[-300:])
# 2e''''. pictures: file("...") in a form file is copied beside the program, checked, decoded and painted
code, result = lumi('build', ROOT / 'tests' / 'image')
check(code == 0 and result.get('ok') and not result.get('diagnostics'), 'image: builds with its picture file',
      str([d['message'] for d in result.get('diagnostics', [])]))
import tempfile
image_report = Path(tempfile.mkdtemp(prefix='image-', dir=TEST_OUT)) / 'report.txt'
run = subprocess.run([str(TEST_OUT / 'image' / 'ImageApp.exe'), str(image_report)], timeout=120, creationflags=FLAGS)
image_lines = image_report.read_text(encoding='utf-8-sig').splitlines() if image_report.exists() else []
check(run.returncode == 0 and len(image_lines) == 8 and all(line.startswith('ok') for line in image_lines),
      'image: the picture is painted fitted and stretched', '; '.join(image_lines) or 'exit %d' % run.returncode)
# 2e'''. lumi migrate: Delphi's forms to form files, and the rules against the schema (tests/run_migrate.py)
run = subprocess.run([sys.executable, '-I', str(ROOT / 'tests' / 'run_migrate.py')], capture_output=True, timeout=600, creationflags=FLAGS)
migrate_lines = run.stdout.decode('utf-8', 'replace').splitlines()
check(run.returncode == 0, "migrate: Delphi's forms", '; '.join(line for line in migrate_lines if line.startswith('[FAIL]')))
# 2f. application services: folders, settings, command line, window state,
#     instances, elevated tasks (tests/app/app_services.py)
code, result = lumi('build', ROOT / 'tests' / 'app')
check(code == 0 and result.get('ok') and not result.get('diagnostics'), 'app services: AppTest builds clean',
      str([d['message'] for d in result.get('diagnostics', [])]))
sys.path.insert(0, str(ROOT / 'tests' / 'app'))
import app_services
app_services.run_all(check, TEST_OUT / 'app' / 'AppTest.exe')
import settings_location
settings_location.run_all(check, TEST_OUT / 'app' / 'AppTest.exe')

# 3. language server
def frame(obj):
    body = json.dumps(obj).encode('utf-8')
    return b'Content-Length: ' + str(len(body)).encode() + b'\r\n\r\n' + body


def read_message(stream):
    length = None
    while True:
        line = stream.readline()
        if not line:
            return None
        line = line.strip()
        if not line:
            break
        if line.lower().startswith(b'content-length:'):
            length = int(line.split(b':')[1])
    return json.loads(stream.read(length))


doc = ROOT / 'tests' / 'negative' / 'bad-form' / 'BadForm.pas'
uri = doc.as_uri()
server = subprocess.Popen([str(LSP)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          creationflags=FLAGS)
server.stdin.write(frame({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize',
                          'params': {'processId': None, 'rootUri': None, 'capabilities': {}}}))
server.stdin.write(frame({'jsonrpc': '2.0', 'method': 'initialized', 'params': {}}))
server.stdin.write(frame({'jsonrpc': '2.0', 'method': 'textDocument/didOpen',
                          'params': {'textDocument': {'uri': uri, 'languageId': 'pascal',
                                                      'version': 1, 'text': doc.read_text(encoding='utf-8')}}}))
server.stdin.flush()
init = read_message(server.stdout)
check(init and init.get('id') == 1 and 'capabilities' in init.get('result', {}), 'lsp: initialize')
published = read_message(server.stdout)
lsp_codes = set()
if published and published.get('method') == 'textDocument/publishDiagnostics':
    for d in published['params']['diagnostics']:
        lsp_codes.add((Path(published['params']['uri']).name, d['range']['start']['line'] + 1, d['code']))
check(published and published['params']['uri'].endswith('BadForm.form'), 'lsp: diagnostics for the form file',
      published['params']['uri'] if published else 'none')
check(expected <= lsp_codes, 'lsp: same codes and lines as the build', str(sorted(lsp_codes)))
server.stdin.write(frame({'jsonrpc': '2.0', 'id': 2, 'method': 'shutdown'}))
server.stdin.write(frame({'jsonrpc': '2.0', 'method': 'exit'}))
server.stdin.flush()
# skip notifications (diagnostics of other files, such as BadForm.css) up to the reply
reply = read_message(server.stdout)
while reply and 'id' not in reply:
    reply = read_message(server.stdout)
check(reply and reply.get('id') == 2, 'lsp: shutdown')
check(server.wait(timeout=10) == 0, 'lsp: exit code 0 after shutdown')

# 4. generated Windows API bindings: every structure has the SDK's size (MSVC);
#    skipped where MSVC or the Windows SDK is not installed
run = subprocess.run(['pwsh', '-NoProfile', '-File', str(ROOT / 'tests' / 'win32' / 'sizecheck.ps1')],
                     capture_output=True, timeout=900, creationflags=FLAGS)
last = (run.stdout.decode('utf-8', errors='replace').strip().splitlines() or [''])[-1]
if run.returncode == 2:
    print('[SKIP] win32: structure sizes against MSVC  (' + last + ')')
else:
    check(run.returncode == 0, 'win32: structure sizes against MSVC', last)

# 5. design host: load dclvcl at run time, Register through REGPROCS, design
#    mode (the designer gets the input), unload and reload
run = subprocess.run([str(ROOT / 'bin' / 'lumidesign.exe'), 'check', '--json'], capture_output=True,
                     timeout=120, creationflags=FLAGS)
lines = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
design = json.loads(lines[-1]) if lines else {}
design_checks = design.get('checks', [])
check(run.returncode == 0 and design.get('ok'), 'design host: lumidesign check',
      f'{sum(c["pass"] for c in design_checks)}/{len(design_checks)} checks')

# 5a. a program as an MCP server over standard input and output (Net.McpServer)
code, result = lumi('build', ROOT / 'tests' / 'net' / 'mcp')
run = subprocess.run([sys.executable, '-I', '-X', 'utf8', str(ROOT / 'tests' / 'net' / 'mcp' / 'test_mcp.py')], capture_output=True, timeout=120,
                     creationflags=FLAGS)
check(code == 0 and run.returncode == 0, 'net: an MCP server over standard input and output',
      '; '.join(l for l in run.stdout.decode('utf-8', 'replace').splitlines() if l.startswith('FAIL')) or run.stderr.decode('utf-8', 'replace')[-200:])

# 5b. it ends clean with every design package loaded and unloaded again: a text a package registered (System.Lang)
#     was still that package's memory, and the exit faulted
#     (the crash report's window waits: no end in time)
try:
    run = subprocess.run([str(ROOT / 'bin' / 'lumidesign.exe'), 'fmt', '--check',
                          str(ROOT / 'tests' / 'shell' / 'units' / 'AddressFrame.form')],
                         capture_output=True, timeout=60, creationflags=FLAGS)
    ended, detail = run.returncode == 0, (run.stdout + run.stderr).decode('utf-8', errors='replace').strip()[-300:]
except subprocess.TimeoutExpired:
    ended, detail = False, 'it did not end'
check(ended, 'design host: lumidesign fmt ends clean', detail)

# 6. an intermittent failure is a failure: run the self-test again
if RUN_CUSTOMERS:
    run = subprocess.run(['pwsh', '-NoProfile', '-File', str(ROOT / 'tests' / 'stress.ps1'), '-Runs', '3'],
                         capture_output=True, timeout=900, creationflags=FLAGS)
    last = (run.stdout.decode('utf-8', errors='replace').strip().splitlines() or [''])[-1]
    check(run.returncode == 0, 'customers: self-test repeated', last)

# 3b. language server quick fix: the missing unit's diagnostic carries the fix,
#     the code action edits the uses clause
doc = ROOT / 'tests' / 'negative' / 'uses' / 'UsesUnit.pas'
server = subprocess.Popen([str(LSP)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, creationflags=FLAGS)
server.stdin.write(frame({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize',
                          'params': {'processId': None, 'rootUri': None, 'capabilities': {}}}))
server.stdin.write(frame({'jsonrpc': '2.0', 'method': 'textDocument/didOpen',
                          'params': {'textDocument': {'uri': doc.as_uri(), 'languageId': 'pascal', 'version': 1,
                                                      'text': doc.read_text(encoding='utf-8')}}}))
server.stdin.flush()
init = read_message(server.stdout)
check(init and init['result']['capabilities'].get('codeActionProvider'), 'lsp: offers code actions')
missing = None
while True:
    m = read_message(server.stdout)
    if not m or m.get('method') != 'textDocument/publishDiagnostics':
        break
    if m['params']['uri'].endswith('UsesUnit.pas'):
        missing = next((d for d in m['params']['diagnostics'] if d.get('data', {}).get('addUses')), None)
        break
check(missing is not None, 'lsp: the diagnostic carries the fix', str(missing))
if missing:
    server.stdin.write(frame({'jsonrpc': '2.0', 'id': 2, 'method': 'textDocument/codeAction',
                              'params': {'textDocument': {'uri': doc.as_uri()}, 'range': missing['range'],
                                         'context': {'diagnostics': [missing]}}}))
    server.stdin.flush()
    reply = read_message(server.stdout)
    while reply and 'id' not in reply:
        reply = read_message(server.stdout)
    actions = (reply or {}).get('result') or []
    edits = [e for a in actions for e in a['edit']['changes'].get(doc.as_uri(), [])]
    check(any(e['newText'] == ', Vcl.Edit' for e in edits), 'lsp: quick fix adds Vcl.Edit to uses',
          str([a['title'] for a in actions]))
server.stdin.write(frame({'jsonrpc': '2.0', 'id': 3, 'method': 'shutdown'}))
server.stdin.write(frame({'jsonrpc': '2.0', 'method': 'exit'}))
server.stdin.flush()
server.wait(timeout=10)

# code insight: the lexer and the outline parser (source\ide\insight) on dialect samples, and every source of the
# platform parsed without failing
code, result = lumi('build', ROOT / 'tests' / 'insight')
check(code == 0, 'insight: builds', str(result)[:200])
if code == 0:
    run = subprocess.run([str(TEST_OUT / 'insight' / 'InsightTest.exe')], capture_output=True, text=True,
                         encoding='utf-8', timeout=120, creationflags=FLAGS)
    bad = [line for line in run.stdout.splitlines() if not line.startswith('ok')]
    check(run.returncode == 0 and not bad, 'insight: lexer and outline', '; '.join(bad) or run.stderr[:200])
    run = subprocess.run([str(TEST_OUT / 'insight' / 'InsightTest.exe'), '--scan', str(ROOT / 'source')],
                         capture_output=True, text=True, encoding='utf-8', timeout=300, creationflags=FLAGS)
    summary = [line for line in run.stdout.splitlines() if line.startswith('scan:')]
    check(run.returncode == 0 and summary, 'insight: every platform source parsed', summary[0] if summary else run.stderr[:200])
# the debugger: a session on tests\debugger\Debuggee (built with debugInfo) - breakpoint, steps, stack, output, end
code, result = lumi('build', ROOT / 'tests' / 'debugger')
check(code == 0, 'debugger: the debuggee builds', str(result)[:200])
if code == 0:
    run = subprocess.run([sys.executable, str(ROOT / 'tests' / 'debugger' / 'session.py')], capture_output=True, text=True,
                         encoding='utf-8', timeout=180, creationflags=FLAGS)
    bad = [line for line in run.stdout.splitlines() if line.startswith('FAIL')]
    check(run.returncode == 0 and not bad, 'debugger: a session', '; '.join(bad) or run.stdout[-300:] + run.stderr[-300:])
# threads that run into each other's breakpoints, calls that end the program
code, result = lumi('build', ROOT / 'tests' / 'debugger' / 'threads')
check(code == 0, 'debugger: the program with threads builds', str(result)[:200])
if code == 0:
    run = subprocess.run([sys.executable, str(ROOT / 'tests' / 'debugger' / 'threads.py')], capture_output=True, text=True,
                         encoding='utf-8', timeout=180, creationflags=FLAGS)
    bad = [line for line in run.stdout.splitlines() if line.startswith('FAIL')]
    check(run.returncode == 0 and not bad, 'debugger: threads', '; '.join(bad) or run.stdout[-300:] + run.stderr[-300:])

# line information through the packages' separate debug files (-Xg): an RTL frame (StrToInt) with its file and
# line from rtl.dbg beside rtl.fpl (bin, where programs run while developed); without the .dbg, the package's
# frame has none (the shipped size)
# the leak report's walk up the frames ends at the stack's end (an access violation in a sound program, 2026-12-22)
code, result = lumi('build', ROOT / 'tests' / 'leaks')
check(code == 0, 'leak report: builds', str(result)[:200])
if code == 0:
    exe = TEST_OUT / 'leaks' / 'LeakFrame.exe'
    leaks = TEST_OUT / 'leaks' / 'leaks.txt'
    ran = subprocess.run([str(exe)], capture_output=True, text=True, timeout=60,
                         creationflags=FLAGS, env=dict(os.environ, LUMI_LEAKS=str(leaks)))
    check(ran.returncode == 0 and ran.stdout.startswith('ok') and leaks.exists(), 'leak report: the walk ends at the end of the stack',
          (ran.stdout + ran.stderr)[-300:])

# a program that ends while its threads allocate: its exit code, and a report that finishes with what it left behind
code, result = lumi('build', ROOT / 'tests' / 'leakthreads')
check(code == 0, 'leak report with running threads: builds', str(result)[:200])
if code == 0:
    exe = TEST_OUT / 'leakthreads' / 'LeakThreads.exe'
    leaks = TEST_OUT / 'leakthreads' / 'leaks.txt'
    wrong = []
    for _ in range(30):
        leaks.unlink(missing_ok=True)
        ran = subprocess.run([str(exe)], capture_output=True, text=True, timeout=60,
                             creationflags=FLAGS, env=dict(os.environ, LUMI_LEAKS=str(leaks)))
        groups = [json.loads(line) for line in leaks.read_text(encoding='utf-8').splitlines()] if leaks.exists() else []
        if (ran.returncode != 7 or not groups or groups[-1]['kind'] != 'done'
                or [group['count'] for group in groups if group.get('name') == 'TLeftBehind'] != [1]):
            wrong.append((ran.returncode, (ran.stdout + ran.stderr)[-200:]))
    check(not wrong, 'leak report with running threads: 30 of 30 complete', str(wrong[:2]))

# a program that ends while its threads free string lists, whose shared encodings are gone by then
code, result = lumi('build', ROOT / 'tests' / 'rtl' / 'exitencoding')
check(code == 0, 'string lists freed at the end: builds', str(result)[:200])
if code == 0:
    exe = TEST_OUT / 'rtl' / 'exitencoding' / 'ExitEncoding.exe'
    codes = [subprocess.run([str(exe)], capture_output=True, timeout=60, creationflags=FLAGS).returncode for _ in range(100)]
    check(set(codes) == {7}, 'string lists freed at the end: 100 of 100', str(sorted(set(codes))))

code, result = lumi('build', ROOT / 'tests' / 'lineinfo')
check(code == 0, 'line info: builds', str(result)[:200])
if code == 0:
    exe = TEST_OUT / 'lineinfo' / 'LineInfo.exe'
    with_dbg = subprocess.run([str(exe)], capture_output=True, text=True, timeout=60, creationflags=FLAGS).stdout
    dbg = ROOT / 'bin' / 'rtl.dbg'
    aside = dbg.with_suffix('.dbg.off')
    dbg.replace(aside)
    try:
        without = subprocess.run([str(exe)], capture_output=True, text=True, timeout=60, creationflags=FLAGS).stdout
    finally:
        aside.replace(dbg)
    check('StrToInt,  line' in with_dbg and 'LineInfo.pas' in with_dbg and 'sysstr.inc' not in without and 'LineInfo.pas' in without,
          'line info: the RTL package from its .dbg, the program from itself', with_dbg[:300] + ' // ' + without[:200])
    source = (ROOT / 'tests' / 'lineinfo' / 'LineInfo.pas').read_text(encoding='utf-8').splitlines()
    for kind in ('raise', 'fault'):
        line = next(i for i, text in enumerate(source, 1) if kind.upper() + ' LINE' in text)
        got = next((text for text in with_dbg.splitlines() if text.startswith(kind + ':')), '')
        check(f' line {line} of ' in got, f'line info: the {kind} on its own line', got)

# a Delphi project's .dproj into X.lumiproj beside it: main source, the shared configuration's defines, search paths
# (without $(BDS) and the like), unit scopes, the referenced units' folders, the application (icon, output folder,
# manifest, version information), the run parameters, the build configurations' own values; never over the folder's project file
import shutil as _shutil
dproj_work = Path(tempfile.mkdtemp(prefix='dproj-', dir=TEST_OUT))
_shutil.copy(ROOT / 'tests' / 'dproj' / 'Sample.dproj', dproj_work)
_shutil.copy(ROOT / 'source' / 'ide' / 'res' / 'default-app.ico', dproj_work / 'Sample_Icon.ico')
imported = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'import', str(dproj_work / 'Sample.dproj'), '--json'],
                          capture_output=True, text=True, encoding='utf-8', timeout=60, creationflags=FLAGS)
made = json.loads((dproj_work / 'Sample.lumiproj').read_text(encoding='utf-8-sig')) if (dproj_work / 'Sample.lumiproj').exists() else {}
again = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'import', str(dproj_work / 'Sample.dproj')],
                       capture_output=True, text=True, encoding='utf-8', timeout=60, creationflags=FLAGS)
check(imported.returncode == 0 and made.get('main') == 'Sample.dpr' and made.get('defines') == ['USE_GRID'] and
      made.get('paths') == ['.', '../shared', 'lib/json', 'units'] and 'Vcl' in made.get('unitScopes', []) and
      again.returncode == 1 and '$(BDS)' in imported.stdout and made.get('icon') == 'Sample_Icon.ico' and
      made.get('outputDir') == 'Win64\\$(CONFIG)' and made.get('executionLevel') == 'requireAdministrator' and
      'manifest' not in made and made.get('versionInfo') == {'version': '2.1.0.0', 'language': 1042,
      'strings': {'CompanyName': 'Lumi', 'ProductName': 'Sample'}} and made.get('runParameters') == '--verbose' and
      made.get('configurations') == {'Debug': {'defines': ['DEBUG'], 'optimize': False, 'rangeChecks': True},
                                     'Release': {'defines': ['RELEASE'], 'debugInfo': False}} and
      made.get('configuration') == 'Debug' and made.get('constantsReadOnly') is True,
      'import: a Delphi .dproj into Sample.lumiproj', json.dumps(made) + ' / ' + imported.stdout[-300:])

# the symbol index (Find Unit, quick fixes): the RTL's names too, and a class that ends at its head
# ("TDictionary<K, V> = class(TOpenAddressingLP<K, V>);") does not swallow the names after it
index_text = (ROOT / 'lib' / 'win64' / 'symbols.txt').read_text(encoding='utf-8')
check('TSTRINGLIST	Classes' in index_text and 'TDICTIONARY	Generics.Collections' in index_text and
      'EXCEPTION	SysUtils' in index_text and not any(line.startswith('ABSTRACT\t') for line in index_text.splitlines()),
      'symbol index: the RTL units', '')
# a class in a class ("TEnumerator = class" in TBaseParams): the outer one's members after it are not the unit's names
check('THTTPREQUEST\tNet.Http.Exchange' in index_text and 'THTTPROUTER\tNet.Http.Router' in index_text and
      'BODYLIMITOF\tNet.Http.Router' not in index_text and 'COPYTO\tSysUtils' not in index_text, 'symbol index: members after a nested class', '')

# the project file's resources linked into the program: read back by name at run time, no warning about the unit
code, result = lumi('build', ROOT / 'tests' / 'resources')
check(code == 0 and not result.get('diagnostics'), 'resources: build', str(result)[:300])
if code == 0:
    said = subprocess.run([str(TEST_OUT / 'resources' / 'ResourceApp.exe')], capture_output=True, text=True,
                          timeout=60, creationflags=FLAGS).stdout
    check('hello from a resource' in said, 'resources: read back by name', said)

print(f'PLATFORM_TESTS {"FAIL" if failures else "OK"} failures={len(failures)}')
sys.exit(1 if failures else 0)
