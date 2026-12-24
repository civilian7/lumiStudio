"""lumi client for a service that takes and gives files (application/octet-stream).

Makes the unit from openapi.json, builds FileClient with it and runs that against the service below, which refuses a
request without the kind the document names.  Exit 0 = all passed.

    python -I tests/net/client/run_client.py
"""
import json
import subprocess
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / 'out' / 'tests' / 'net-client'
LUMI = ROOT / 'bin' / 'lumi.exe'
FILE = 'application/octet-stream'
files = {}


class Service(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def log_message(self, *arguments):
        pass

    def answer(self, status, kind='', body=b''):
        self.send_response(status)
        if kind:
            self.send_header('Content-Type', kind)
        if status != 204:
            self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def body(self, kind):
        content = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        if self.headers.get('Content-Type') == kind:
            return content
        self.answer(415, 'application/problem+json', b'{"title": "not the kind of the document"}')
        return None

    def do_POST(self):
        address = urlsplit(self.path)
        content = self.body(FILE if address.path == '/files' else 'application/json')
        if content is None:
            return
        if address.path == '/files':
            files[7] = content
            stored = {'Id': 7, 'Name': parse_qs(address.query)['name'][0], 'Size': len(content)}
            content = json.dumps(stored).encode()
        self.answer(201 if address.path == '/files' else 200, 'application/json', content)

    def do_PUT(self):
        content = self.body(FILE)
        if content is not None:
            files[int(self.path.rsplit('/', 1)[1])] = content
            self.answer(204)

    def do_GET(self):
        content = files.get(int(self.path.rsplit('/', 1)[1]))
        if content is None:
            self.answer(404, 'application/problem+json', b'{"title": "Not Found", "detail": "no such file"}')
        else:
            # the kind of that one file, not the document's
            self.answer(200, 'text/plain; charset=utf-8', content)


def run(*command):
    done = subprocess.run([str(part) for part in command], capture_output=True, text=True, encoding='utf-8',
                          errors='replace', timeout=300)
    if done.returncode:
        print(done.stdout + done.stderr)
        sys.exit('FAILED ' + ' '.join(str(part) for part in command))
    return done.stdout


OUT.mkdir(parents=True, exist_ok=True)
document = OUT / 'openapi.json'
document.write_bytes((HERE / 'openapi.json').read_bytes())
run(LUMI, 'client', document)
run(LUMI, 'build', HERE)
server = ThreadingHTTPServer(('127.0.0.1', 0), Service)
threading.Thread(target=server.serve_forever, daemon=True).start()
program = next((ROOT / 'out' / 'tests').rglob('FileClient.exe'))
print(run(program, f'http://127.0.0.1:{server.server_port}').strip())
server.shutdown()
