"""lumiodbc's connection strings: SQL Server is encrypted and its certificate checked unless the address says otherwise,
with every one of Microsoft's drivers; a DSN and other databases' drivers get nothing the address does not have.

Builds third_party\\src\\db\\odbc\\connection_string_test.cpp with the driver's own sources and runs it. No server and no
ODBC driver is needed. Without Visual Studio the test is skipped (exit code 0, one line that says so).

    python -I tests\\db\\odbc_connection_string.py
"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SOURCE = ROOT / 'third_party' / 'src'
OUT = ROOT / 'out' / 'tests' / 'odbc_connection_string'
FLAGS = subprocess.CREATE_NO_WINDOW

BUILD = f'''
$ErrorActionPreference = 'Stop'
. '{SOURCE / 'VisualStudio.ps1'}'
try {{ $vs = Find-VisualStudio }} catch {{ Write-Output "$_"; exit 77 }}
& $vs.CMake -S '{SOURCE / 'db' / 'odbc'}' -B '{OUT}' -G $vs.Generator -A x64
if ($LASTEXITCODE -ne 0) {{ exit 1 }}
& $vs.CMake --build '{OUT}' --config Release --target connection_string_test -- /nologo /verbosity:minimal
exit $LASTEXITCODE
'''


def main():
    built = subprocess.run(['powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', BUILD],
                           capture_output=True, creationflags=FLAGS)
    if built.returncode == 77:
        print('ok skipped: no Visual Studio with the C++ tools')
        return 0
    if built.returncode != 0:
        print('FAIL the test did not build')
        print(built.stdout.decode('mbcs', 'replace')[-2000:] + built.stderr.decode('mbcs', 'replace')[-2000:])
        return 1
    run = subprocess.run([str(OUT / 'Release' / 'connection_string_test.exe')], capture_output=True, timeout=60,
                         creationflags=FLAGS)
    print(run.stdout.decode('utf-8', 'replace').replace('\r\n', '\n').strip())
    return run.returncode


if __name__ == '__main__':
    sys.exit(main())
