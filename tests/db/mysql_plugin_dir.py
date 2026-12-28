"""lumimysql finds the MySQL authentication plugins beside libmariadb.dll, not through PATH or the program's folder.

A fake server sends a MySQL 8 handshake asking for caching_sha2_password and answers the client's reply with
"Access denied". Reaching that answer means the plugin was loaded; without it the error is "Plugin ... could not be
loaded". PATH is emptied of every folder holding a copy of the plugin, so only the folder of libmariadb.dll can serve.

    python -I tests\\db\\mysql_plugin_dir.py [folder of lumimysql.dll]     (default: bin)
"""
import ctypes
import os
import socket
import struct
import sys
import tempfile
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
DLL_DIR = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'bin'
PLUGIN = 'caching_sha2_password'
DENIED = 'Access denied (fake server)'


def packet(seq, payload):
    return struct.pack('<I', len(payload))[:3] + bytes([seq]) + payload


def handshake():
    caps = 0x00000001 | 0x00000008 | 0x00000200 | 0x00002000 | 0x00008000 | 0x00010000 | 0x00020000 | 0x00080000
    scramble = b'abcdefghijklmnopqrst'
    return (b'\x0a' + b'8.0.36\x00' + struct.pack('<I', 7) + scramble[:8] + b'\x00'
            + struct.pack('<H', caps & 0xFFFF) + b'\x21' + struct.pack('<H', 2) + struct.pack('<H', caps >> 16)
            + bytes([21]) + b'\x00' * 10 + scramble[8:] + b'\x00' + PLUGIN.encode() + b'\x00')


def serve(listener):
    for _ in range(3):
        try:
            conn, _ = listener.accept()
        except OSError:
            return
        with conn:
            conn.settimeout(5)
            conn.sendall(packet(0, handshake()))
            try:
                head = conn.recv(4)
                if len(head) < 4:
                    continue
                conn.recv(int.from_bytes(head[:3], 'little'))
                # as a MySQL 8 server does when the reply came from another plugin: switch to caching_sha2_password
                # (a missing plugin in the handshake itself is passed over quietly, this one is an error)
                seq = head[3] + 1
                conn.sendall(packet(seq, b'\xfe' + PLUGIN.encode() + b'\x00' + b'abcdefghijklmnopqrst\x00'))
                head = conn.recv(4)
                if len(head) < 4:
                    continue
                conn.recv(int.from_bytes(head[:3], 'little'))
                conn.sendall(packet(head[3] + 1, b'\xff' + struct.pack('<H', 1045) + b'#28000' + DENIED.encode()))
            except OSError:
                continue


def main():
    os.environ['PATH'] = ';'.join(p for p in os.environ.get('PATH', '').split(';')
                                  if p and not (Path(p) / f'{PLUGIN}.dll').exists())
    os.environ.pop('MARIADB_PLUGIN_DIR', None)
    os.chdir(tempfile.gettempdir())

    listener = socket.socket()
    listener.bind(('127.0.0.1', 0))
    listener.listen(3)
    port = listener.getsockname()[1]
    threading.Thread(target=serve, args=(listener,), daemon=True).start()

    lib = ctypes.WinDLL(str(DLL_DIR / 'lumimysql.dll'), winmode=0x00000008)  # LOAD_WITH_ALTERED_SEARCH_PATH
    lib.LumiMysql_GetErrorMessage.restype = ctypes.c_wchar_p
    handle = ctypes.c_void_p()
    code = lib.LumiMysql_Open(f'mysql://user:pass@127.0.0.1:{port}/db?sslmode=disable', ctypes.byref(handle))
    message = lib.LumiMysql_GetErrorMessage(handle) if handle else ''
    if handle:
        lib.LumiMysql_Close(handle)
    listener.close()

    ok = code != 0 and DENIED in (message or '')
    print(('ok   ' if ok else 'FAIL ') + f'mysql: {PLUGIN} loads from the folder of libmariadb.dll ({message})')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
