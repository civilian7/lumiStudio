"""A service project from beginning to end: the IDE's template, its build and tests, the client lumi makes for it, lumi run
with that client, and the changes that break a client. Run: python -I tests/server/run_project.py

Needs lumi, the platform library and lumiserver (source/server/host) built.
"""
from concurrent.futures import ThreadPoolExecutor
import copy
import hashlib
import http.client
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import time

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parents[2]
TEMPLATE = ROOT / 'source' / 'ide' / 'data' / 'projects' / 'service'
WORK = ROOT / 'out' / 'tests' / 'server' / 'project'
LUMI = ROOT / 'bin' / 'lumi.exe'
SERVER = ROOT / 'bin' / 'lumiserver.exe'
ENVIRONMENT = dict(os.environ)
ENVIRONMENT['PATH'] = os.pathsep.join([str(ROOT / 'bin'), str(ROOT / 'third_party' / 'win64'), os.environ['PATH']])
failures = []

CALLER = r'''program Caller;

{$APPTYPE CONSOLE}

{$REGION 'uses'}
uses
  System.SysUtils,
  Stock.Client;
{$ENDREGION}

procedure Check(AOk: Boolean; const AName: string);
begin
  WriteLn(if AOk then '[OK]   ' else '[FAIL] ', 'client: ', AName);
end;

function StatusOf(const AWork: TProc): Integer;
begin
  Result := 200;
  try
    AWork();
  except
    on E: EStockError do
    begin
      Result := E.Status;
      WriteLn('  ', E.Status, ' ', E.Message, ' ', E.RequestId);
    end;
  end;
end;

begin
  var Client := autofree TStockClient.Create(ParamStr(1));
  var Item := Default(TItem);
  Item.Name := '연필 & "지우개"';
  Item.Quantity := 3;
  Item := Client.PostStock(Item);
  Check((Item.Id > 0) and (Item.RowVersion > 0), 'a row added');
  Check(Client.GetStockById(Item.Id).Name = '연필 & "지우개"', 'a row read');

  var Filter := Default(TGetStockFindQuery);
  Filter.Name := '연필 & "';
  Check(Length(Client.GetStockFind(Filter)) = 1, 'a value after the ? in any letters');
  Filter.Name := '펜';
  Check(Length(Client.GetStockFind(Filter)) = 0, 'an empty array');

  var Page := Default(TGetStockQuery);
  Page.Limit := 1;
  Check(Length(Client.GetStock(Page).Items) = 1, 'a page');

  var Changed := Client.PutStockById(Item.Id, Item);
  Check(Changed.RowVersion <> Item.RowVersion, 'a row changed');
  Check(StatusOf(procedure begin Client.PutStockById(Item.Id, Item); end) = 409, 'a stale row is an error with its status');
  Item.Name := '';
  Check(StatusOf(procedure begin Client.PostStock(Item); end) = 400, 'a bad row is an error with its status');
  Client.DeleteStockById(Item.Id);
  Check(StatusOf(procedure begin Client.GetStockById(Item.Id); end) = 404, 'a row removed');
end.
'''


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments, timeout=300):
    run = subprocess.run([str(LUMI), *map(str, arguments), '--json'], capture_output=True, timeout=timeout, env=ENVIRONMENT)
    text = run.stdout.decode('utf-8', 'replace')
    lines = [line for line in text.splitlines() if line.startswith('{')]
    return run.returncode, json.loads(lines[-1]) if lines else {'diagnostics': [], 'text': text}


def errors(report):
    return [f"{each['code']} {each['message']}" for each in report['diagnostics'] if each['severity'] == 'error']


def new_project(name):
    """as File > New > Project writes it (IdeNewProject.pas)"""
    folder = WORK / name
    values = {'Name': name, 'LowerName': name.lower(), 'Title': name, 'Description': 'A service.'}

    def held(text):
        for key, value in values.items():
            text = text.replace(f'$({key})', value)
        return text
    files = json.loads((TEMPLATE / 'template.json').read_text(encoding='utf-8'))['files']
    for target, source in files.items():
        path = folder / held(target)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(held((TEMPLATE / source).read_text(encoding='utf-8')), encoding='utf-8')
    return folder


def compile_program(name, text, client):
    folder = WORK / name
    folder.mkdir()
    (folder / f'{name}.fpr').write_text(text, encoding='utf-8')
    (folder / f'{name}.lumiproj').write_text(json.dumps({'main': f'{name}.fpr', 'paths': ['.', os.path.relpath(client.parent, folder)],
                                                         'appType': 'console'}), encoding='utf-8')
    code, report = lumi('build', folder)
    return code, report


def test_run(project):
    code, report = compile_program('Caller', CALLER, project / 'client' / 'Stock.Client.pas')
    check(code == 0, 'the client compiles', str(errors(report)))
    if code != 0:
        return
    config = project / 'config' / 'server.json'
    config.write_text(config.read_text(encoding='utf-8').replace('8080', '0'), encoding='utf-8')
    output = WORK / 'run.txt'
    with open(output, 'wb') as stream:
        process = subprocess.Popen([str(LUMI), 'run', str(project)], stdout=stream, stderr=subprocess.STDOUT, env=ENVIRONMENT,
                                   creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
    try:
        port = 0
        end = time.time() + 60
        while not port and time.time() < end and process.poll() is None:
            for line in output.read_bytes().decode('utf-8', 'replace').splitlines():
                if 'listening on 127.0.0.1:' in line:
                    port = int(line.rsplit(':', 1)[1])
            time.sleep(0.05)
        check(port > 0, 'lumi run serves the project', output.read_bytes().decode('utf-8', 'replace')[-800:])
        if port:
            run = subprocess.run([report['output'], f'http://127.0.0.1:{port}'], capture_output=True, timeout=60, env=ENVIRONMENT)
            text = run.stdout.decode('utf-8', 'replace')
            print(text.rstrip())
            check(run.returncode == 0 and '[FAIL]' not in text and text.count('[OK]') == 9, 'the client talks to it',
                  run.stderr.decode('utf-8', 'replace'))

            def status(path, host=None):
                connection = http.client.HTTPConnection('127.0.0.1', port, timeout=20)
                try:
                    connection.request('GET', path, headers={'Host': host} if host else {})
                    return connection.getresponse().status
                finally:
                    connection.close()
            check(status('/openapi.json') == 200, 'the document is served')
            check(status('/stock', f'evil.example:{port}') == 401, 'the developer is not let in under another host name')
    finally:
        if process.poll() is None:
            process.send_signal(signal.CTRL_BREAK_EVENT)
            try:
                process.wait(30)
            except subprocess.TimeoutExpired:
                subprocess.run(['taskkill', '/T', '/F', '/PID', str(process.pid)], capture_output=True)
    text = output.read_bytes().decode('utf-8', 'replace')
    check(process.returncode == 0 and 'run: ok' in text, 'Ctrl+Break ends both in order', f'{process.returncode} {text[-400:]}')


def test_package(project):
    """what lumi package makes runs somewhere else, without anything of bin"""
    stray = project / 'out' / 'dist' / 'releases' / '0.9' / 'old.fpl'
    stray.parent.mkdir(parents=True)
    stray.write_bytes(b'old')
    settings = json.loads((project / 'Stock.lumiproj').read_text(encoding='utf-8'))
    settings['versionInfo'] = {'version': '1.2.0'}
    settings['package'] = {'files': ['README.md', 'config/*.json'], 'exclude': ['services/config/*']}
    (project / 'Stock.lumiproj').write_text(json.dumps(settings), encoding='utf-8')
    code, report = lumi('package', project)
    dist = project / 'out' / 'dist'
    check(code == 0 and Path(report['package']['dist']) == dist, 'package: made', str(errors(report)))
    if code != 0:
        return
    release = dist / 'releases' / '1.2.0'
    files = {path.relative_to(release).as_posix(): path for path in release.rglob('*') if path.is_file()}
    listed = json.loads(files.pop('manifest.json').read_text(encoding='utf-8'))
    check(listed == {'release': '1.2.0', 'files': {name: hashlib.sha256(path.read_bytes()).hexdigest()
                                                   for name, path in files.items()}}, 'package: the manifest has every file')
    check({'lumiserver.exe', 'lumiserverctl.exe', 'serverconsole.fpl', 'server.fpl', 'lumisqlite.dll', 'services/Stock.fpl',
           'services/README.md'} <= set(files) and not {'services/config/server.json', 'vcl.fpl', 'servertesting.fpl'} & set(files),
          'package: the files of a server', str(sorted(files)))
    check(not stray.parent.exists() and (dist / 'current.txt').read_text(encoding='utf-8').strip() == '1.2.0',
          'package: nothing of a release before')
    code, report = lumi('package', project, '--eject')
    check(code == 1 and 'LUMI0040' in str(errors(report)), 'package: no installer script', str(errors(report)))

    root = WORK / 'my server'
    shutil.move(dist, root)
    config = root / 'config' / 'server.json'
    config.write_text(config.read_text(encoding='utf-8').replace('8080', '0'), encoding='utf-8')
    release = root / 'releases' / '1.2.0'
    environment = dict(os.environ, PATH=os.path.join(os.environ['SystemRoot'], 'System32'))
    output = WORK / 'package.txt'
    with open(output, 'wb') as written:
        server = subprocess.Popen([str(release / 'lumiserver.exe'), 'supervise', str(config), '--installation', str(root)],
                                  stdout=written, stderr=subprocess.STDOUT, env=environment,
                                  creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
    try:
        status, end = {}, time.time() + 30
        while time.time() < end and not status.get('worker', {}).get('ready'):
            time.sleep(0.2)
            run = subprocess.run([str(release / 'lumiserverctl.exe'), 'status', '--config', str(config), '--json'],
                                 capture_output=True, env=environment, timeout=30)
            status = json.loads(run.stdout) if run.returncode == 0 else {}
        check(status.get('release') == '1.2.0' and status.get('state') == 'running', 'package: runs where it was put',
              str(status) + output.read_text(encoding='utf-8', errors='replace')[-600:])
        if status.get('worker'):
            connection = http.client.HTTPConnection('127.0.0.1', status['worker']['port'], timeout=10)
            connection.request('GET', '/stock')
            check(connection.getresponse().status == 401, 'package: nobody comes in without a token')
            connection.close()
    finally:
        if server.poll() is None:
            server.send_signal(signal.CTRL_BREAK_EVENT)
            server.wait(30)


def test_changes(project):
    """the published document is made to say what the service does not do (any more)"""
    published = project / 'openapi.json'
    now = json.loads(published.read_text(encoding='utf-8-sig'))

    def told(name, change, *expected):
        document = copy.deepcopy(now)
        change(document)
        published.write_text(json.dumps(document), encoding='utf-8')
        code, report = lumi('check', project)
        found = errors(report)
        ok = len(found) == len(expected) and code == (1 if expected else 0) and \
            all(any(part in line and line.startswith('LUMI0081') for line in found) for part in expected)
        check(ok, 'changes: ' + name, str(found))

    item = lambda document: document['components']['schemas']['TItem']
    told('none', lambda document: None)
    told('a route that is gone', lambda document: document['paths'].update({'/stock/old': {'get': document['paths']['/stock']['get']}}),
         'GET /stock/old is gone')
    told('only another name in the address', lambda document: document['paths'].update(
        {'/stock/{number}': document['paths'].pop('/stock/{id}')}))
    told('a field answered no more, taken no more', lambda document: item(document)['properties'].update({'Color': {'type': 'string'}}),
         *['Color is not answered any more'] * 5, *['Color is not taken any more'] * 2)
    told('a field that is new', lambda document: item(document)['properties'].pop('Memo'))
    told('a field needed now', lambda document: item(document).update({'required': []}), *['Name must be given now'] * 2)
    told('a narrower limit', lambda document: item(document)['properties']['Name'].update({'maxLength': 99}),
         *['maxLength is 40 now, was 99'] * 2)
    told('a wider limit', lambda document: item(document)['properties']['Name'].update({'maxLength': 9}))
    told('another type', lambda document: document['paths']['/stock/find']['get']['responses']['200']['content']['application/json']
         .update({'schema': {'type': 'string'}}), 'GET /stock/find answer is array now, was string')
    told('a token now', lambda document: document['paths']['/stock/find']['get'].update({'security': []}),
         'GET /stock/find needs a token now')
    told('a role now', lambda document: document['paths']['/stock/{id}']['delete'].update({'x-lumi-roles': ['user']}),
         'DELETE /stock/{id} needs the role manager now')

    code, report = lumi('client', project)
    check(code == 0 and lumi('check', project)[0] == 0, 'changes: lumi client publishes them', str(errors(report)))


def test_document():
    """a document with what the template has not: other types, names Pascal keeps, a record that holds itself"""
    folder = WORK / 'document'
    folder.mkdir()
    answer = lambda schema: {'200': {'description': 'OK', 'content': {'application/json': {'schema': schema}}}}
    ref = lambda name: {'$ref': '#/components/schemas/' + name}
    parameter = lambda name, where, schema, needed: {'name': name, 'in': where, 'required': needed, 'schema': schema}
    state = {'type': 'string', 'enum': ['Open', 'Closed'], 'x-lumi-type': 'TState'}
    document = {'openapi': '3.1.0', 'info': {'title': 'old orders', 'version': '1'}, 'paths': {
        '/orders/{code}/lines': {
            'get': {'operationId': 'GetLines', 'summary': 'the {lines}', 'responses': answer({'type': 'array', 'items': ref('TLine')}),
                    'parameters': [parameter('code', 'path', {'type': 'string'}, True), parameter('type', 'query', {'type': 'string'}, True),
                                   parameter('from', 'query', {'type': 'string', 'format': 'date-time'}, False),
                                   parameter('State', 'query', state, False), parameter('all', 'query', {'type': 'boolean'}, True),
                                   parameter('Least', 'query', {'type': 'number', 'x-lumi-type': 'Currency'}, False)]},
            'patch': {'operationId': 'PatchLines', 'parameters': [parameter('code', 'path', {'type': 'string'}, True)],
                      'requestBody': {'content': {'application/json': {'schema': ref('TLine')}}}, 'responses': answer(ref('TLine'))}},
        '/orders/names': {'get': {'operationId': 'GetNames', 'responses': answer({'type': 'array', 'items': {'type': 'string'}})}},
    }, 'components': {'schemas': {'TLine': {'type': 'object', 'properties': {
        'begin': {'type': 'string'}, 'unit-price': {'type': 'number', 'x-lumi-type': 'Currency'}, 'State': state,
        'Lines': {'type': 'array', 'items': ref('TLine')}, 'Made': {'type': 'string', 'format': 'date-time', 'x-lumi-type': 'TDate'},
        'Count': {'type': 'integer', 'format': 'int32'}}}}}}
    path = folder / 'orders.json'
    path.write_text(json.dumps(document), encoding='utf-8')
    code, report = lumi('client', path)
    check(code == 0 and Path(report['output']).name == 'OldOrders.Client.pas', 'document: its client', str(report))
    if code == 0:
        code, report = compile_program('Orders', 'program Orders;\n\nuses\n  OldOrders.Client;\n\nbegin\n  var Line: TLine;\n'
                                       "  Line.unit_price := 1;\n  Line.begin_ := '';\n  Line.State := TState.Closed;\nend.\n",
                                       folder / 'OldOrders.Client.pas')
        check(code == 0, 'document: the client compiles', str(errors(report)))

    path = folder / 'bad.json'
    document['paths']['/orders/names']['get']['responses'] = answer({'oneOf': []})
    path.write_text(json.dumps(document), encoding='utf-8')
    code, report = lumi('client', path, '--out=' + str(folder / 'Bad.pas'))
    check(code == 1 and 'LUMI0082 GET /orders/names' in ' '.join(errors(report)) and not (folder / 'Bad.pas').exists(),
          'document: a type unknown here is refused', str(report))


def test_broken():
    """the routes are looked at by every build"""
    project = new_project('Broken')
    source = project / 'Broken.Service.pas'
    source.write_text(source.read_text(encoding='utf-8').replace("'/find'", "'find'"), encoding='utf-8')
    code, report = lumi('build', project)
    check(code == 1 and any(line.startswith('LUMI0080') and 'find' in line for line in errors(report)), 'a bad route fails the build',
          str(report['diagnostics'])[:600])


def main():
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    project = new_project('Stock')
    code, report = lumi('client', project)
    check(code == 0 and (project / 'openapi.json').exists(), 'the template builds, its client is made', str(errors(report)))
    if code != 0:
        return
    changed, packed = WORK / 'Changed', WORK / 'Packed'
    shutil.copytree(project, changed / 'Stock')
    shutil.copytree(project, packed / 'Stock')

    def test_tests():
        code, report = lumi('tests', project / 'tests')
        check(code == 0, "the template's tests", str(report)[:600])
    with ThreadPoolExecutor(6) as pool:
        for result in [pool.submit(test) for test in (test_tests, lambda: test_run(project), lambda: test_changes(changed / 'Stock'),
                                                      lambda: test_package(packed / 'Stock'),
                                                      test_document, test_broken)]:
            try:
                result.result()
            except Exception as error:
                check(False, 'a test broke off', repr(error))


if __name__ == '__main__':
    main()
    print('PROJECT FAILED: ' + ', '.join(failures) if failures else 'PROJECT OK')
    sys.exit(1 if failures else 0)
