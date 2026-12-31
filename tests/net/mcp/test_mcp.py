"""Net.McpServer over standard input and output, as an MCP client uses it.

  bin\\lumi.exe build tests\\net\\mcp
  python -I tests\\net\\mcp\\test_mcp.py [the program, when it is somewhere else]
"""
import base64
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
APP = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'out' / 'tests' / 'net' / 'mcp' / 'McpApp.exe'
NO_WINDOW = getattr(subprocess, 'CREATE_NO_WINDOW', 0)
failures = 0


def check(ok, what, detail=''):
    global failures
    failures += not ok
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f': {detail}'))


def talk(data):
    """the program's answers to the bytes data, and how it ended"""
    run = subprocess.run([str(APP)], input=data, capture_output=True, timeout=30, creationflags=NO_WINDOW)
    return [json.loads(line) for line in run.stdout.decode('utf-8').splitlines()], run


def request(number, method, params=None):
    message = {'jsonrpc': '2.0', 'id': number, 'method': method}
    if params is not None:
        message['params'] = params
    return (json.dumps(message, ensure_ascii=False) + '\n').encode('utf-8')


def call(number, name, arguments=None):
    return request(number, 'tools/call', {'name': name} | ({'arguments': arguments} if arguments is not None else {}))


long_text = '가나다 "따옴표"\n줄 ' * 40000
answers, run = talk(
    b'\xef\xbb\xbf' + request(1, 'initialize', {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 't', 'version': '1'}})
    + b'{"jsonrpc":"2.0","method":"notifications/initialized"}\r\n\r\n'
    + request('two', 'tools/list')
    + call(3, 'echo', {'text': '한글 😀'})
    + call(4, 'picture')
    + call(5, 'sum', {'a': 2, 'b': 40})
    + call(6, 'fail')
    + call(7, 'nothing')
    + request(8, 'resources/list')
    + b'not json\n'
    + request(9, 'ping')
    + call(10, 'echo', {'text': long_text}))
by_id = {answer['id']: answer for answer in answers}
check(run.returncode == 0 and len(answers) == 11, 'every request answered, notifications not, a clean end', (run.returncode, len(answers)))

start = by_id[1]['result']
check(start['protocolVersion'] == '2025-03-26' and start['serverInfo'] == {'name': 'McpApp', 'version': '1.2.3'}
      and 'tools' in start['capabilities'], 'initialize', start)
check(start['instructions'] == 'refusals: 5', 'bad names and schemas are refused', start['instructions'])
tools = {tool['name']: tool for tool in by_id['two']['result']['tools']}
check(list(tools) == ['echo', 'picture', 'sum', 'fail'] and tools['echo']['title'] == 'Echo'
      and tools['echo']['inputSchema']['required'] == ['text'] and tools['picture']['inputSchema'] == {'type': 'object'}
      and 'outputSchema' in tools['sum'], 'tools/list', tools)
check(tools['echo']['annotations'] == {'readOnlyHint': True, 'destructiveHint': False, 'idempotentHint': True, 'openWorldHint': False}
      and tools['fail']['annotations']['destructiveHint'], 'the hints', tools['echo'].get('annotations'))
check(by_id[3]['result'] == {'content': [{'type': 'text', 'text': '한글 😀'}], 'isError': False}, 'text', by_id[3])
check(b'echo was called' in run.stderr, "the program's own writing goes to standard error", run.stderr[:200])
picture = by_id[4]['result']['content']
check(picture[0]['mimeType'] == 'image/png' and base64.b64decode(picture[0]['data']) == b'\x89PNG\r\n\x1a\n'
      and picture[1]['text'] == 'drawn', 'a picture', picture)
total = by_id[5]['result']
check(total['structuredContent'] == {'sum': 42} and json.loads(total['content'][0]['text']) == {'sum': 42}, 'structured, and as text', total)
check(by_id[6]['result'] == {'content': [{'type': 'text', 'text': 'it failed on purpose'}], 'isError': True}, 'a failing tool', by_id[6])
check(by_id[7]['error']['code'] == -32602 and by_id[8]['error']['code'] == -32601 and by_id[None]['error']['code'] == -32700
      and by_id[9]['result'] == {}, 'the errors, and it goes on', answers[6:10])
check(by_id[10]['result']['content'][0]['text'] == long_text, 'a long message', len(json.dumps(by_id[10])))

answers, run = talk(request(1, 'initialize', {'protocolVersion': '1999-01-01'}))
check(answers[0]['result']['protocolVersion'] == '2025-11-25', 'an unknown version: the newest here', answers)

# a question at a time: each is answered before the next is asked
program = subprocess.Popen([str(APP)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                           creationflags=NO_WINDOW)
try:
    got = []
    for number in range(3):
        program.stdin.write(request(number, 'ping'))
        program.stdin.flush()
        got.append(json.loads(program.stdout.readline())['id'])
    program.stdin.close()
    check(got == [0, 1, 2] and program.wait(10) == 0, 'a question at a time', got)
finally:
    program.kill()
sys.exit(1 if failures else 0)
