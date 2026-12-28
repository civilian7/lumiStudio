"""A library for others: lumi header's Pascal unit, C header and C# class of tests\\library\\shapes, each called; and
tests\\library\\orders, a form as an ActiveX control (.ocx), on a form of another program.

python -I tests\\run_library.py
The C caller needs Visual C++, the C# one the .NET SDK: without them they are said to be skipped.
Prints LIBRARY OK, exit code 0, when every check passes."""

import ctypes
from ctypes import wintypes
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
WORK = ROOT / 'out' / 'tests' / 'library-work'
SDK = WORK / 'shapes' / 'out' / 'sdk'
FLAGS = subprocess.CREATE_NO_WINDOW
ENVIRONMENT = {**os.environ, 'PATH': f"{ROOT / 'bin'};{ROOT / 'third_party' / 'win64'};{os.environ['PATH']}"}
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[-1500:]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)
    return ok


def run(name, command, folder=WORK, environment=ENVIRONMENT, timeout=600):
    done = subprocess.run(command, capture_output=True, cwd=folder, env=environment, timeout=timeout, creationflags=FLAGS)
    said = (done.stdout + done.stderr).decode('utf-8', errors='replace')
    check(done.returncode == 0, name, said)
    return said


def lumi(name, *arguments):
    return run(name, [str(ROOT / 'bin' / 'lumi.exe'), *map(str, arguments)])


class STARTUPINFO(ctypes.Structure):
    _fields_ = [('cb', wintypes.DWORD), ('lpReserved', wintypes.LPWSTR), ('lpDesktop', wintypes.LPWSTR),
                ('lpTitle', wintypes.LPWSTR), ('numbers', wintypes.DWORD * 8), ('wShowWindow', wintypes.WORD),
                ('cbReserved2', wintypes.WORD), ('handles', ctypes.c_void_p * 4)]


class PROCESS_INFORMATION(ctypes.Structure):
    _fields_ = [('hProcess', wintypes.HANDLE), ('hThread', wintypes.HANDLE), ('ids', wintypes.DWORD * 2)]


def on_own_desktop(command, folder, path, seconds):
    """A program with windows, on a desktop nobody looks at; False when it did not end in time (it is ended)."""
    user = ctypes.WinDLL('user32', use_last_error=True)
    kernel = ctypes.WinDLL('kernel32', use_last_error=True)
    user.CreateDesktopW.restype = wintypes.HANDLE
    user.CreateDesktopW.argtypes = [wintypes.LPCWSTR, wintypes.LPCWSTR, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD,
                                    ctypes.c_void_p]
    user.CloseDesktop.argtypes = [wintypes.HANDLE]
    kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
    kernel.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    name = f'lumi-library-{os.getpid()}'
    desktop = user.CreateDesktopW(name, None, None, 0, 0x10000000, None)
    if not desktop:
        raise ctypes.WinError(ctypes.get_last_error())
    startup = STARTUPINFO(cb=ctypes.sizeof(STARTUPINFO), lpDesktop=name)
    process = PROCESS_INFORMATION()
    before = os.environ['PATH']
    os.environ['PATH'] = path
    try:
        line = ctypes.create_unicode_buffer(subprocess.list2cmdline(command))
        if not kernel.CreateProcessW(None, line, None, None, False, FLAGS, None, str(folder), ctypes.byref(startup),
                                     ctypes.byref(process)):
            raise ctypes.WinError(ctypes.get_last_error())
    finally:
        os.environ['PATH'] = before
    ended = kernel.WaitForSingleObject(process.hProcess, seconds * 1000) == 0
    if not ended:
        kernel.TerminateProcess(process.hProcess, 1)
    kernel.CloseHandle(process.hThread)
    kernel.CloseHandle(process.hProcess)
    user.CloseDesktop(desktop)
    return ended


def c_caller(library):
    finder = Path(os.environ.get('ProgramFiles(x86)', '')) / 'Microsoft Visual Studio/Installer/vswhere.exe'
    found = subprocess.run([str(finder), '-latest', '-prerelease', '-property', 'installationPath'], capture_output=True, text=True,
                           creationflags=FLAGS).stdout.strip() if finder.exists() else ''
    setup = Path(found) / 'VC/Auxiliary/Build/vcvars64.bat'
    if not found or not setup.exists():
        return print('[SKIP] C: no Visual C++')
    script = WORK / 'caller.bat'
    script.write_text(f'@call "{setup}" >nul\r\n@lib /nologo /def:"{SDK}\\Shapes.def" /machine:x64 /out:Shapes.lib || exit /b 1\r\n'
                      f'@cl /nologo /W3 /WX /I"{SDK}" caller.c Shapes.lib || exit /b 1\r\n'
                      f'@cl /nologo /W3 /WX /TP /c /I"{SDK}" /Fo:header.obj header.cpp || exit /b 1\r\n', encoding='mbcs')
    shutil.copy(WORK / 'callers' / 'caller.c', WORK)
    (WORK / 'header.cpp').write_text('#include "Shapes.h"\nint version() { return Version(); }\n')
    run('C: compiled, and the header as C++', ['cmd', '/c', str(script)])
    if (WORK / 'caller.exe').exists():
        run('C: called', [str(WORK / 'caller.exe')], environment={**ENVIRONMENT, 'PATH': f"{library.parent};{ENVIRONMENT['PATH']}"})


def csharp_caller(library):
    dotnet = shutil.which('dotnet')
    versions = subprocess.run([dotnet, '--list-sdks'], capture_output=True, text=True, creationflags=FLAGS).stdout.split() if dotnet else []
    if not versions:
        return print('[SKIP] C#: no .NET SDK')
    newest = [line for line in versions if line[0].isdigit()][-1]
    folder = WORK / 'csharp'
    folder.mkdir()
    for name in ('Caller.cs', 'Caller.csproj'):
        shutil.copy(WORK / 'callers' / name, folder)
    shutil.copy(SDK / 'Shapes.cs', folder)
    framework = f"net{newest.split('.')[0]}.0"
    run('C#: compiled', [dotnet, 'build', '-c', 'Release', '-o', 'bin', f'-p:CallerFramework={framework}', '--nologo'], folder)
    program = folder / 'bin' / 'Caller.exe'
    if program.exists():
        run('C#: called', [str(program)], environment={**ENVIRONMENT, 'PATH': f"{library.parent};{ENVIRONMENT['PATH']}"})


if WORK.exists():
    shutil.rmtree(WORK)
shutil.copytree(ROOT / 'tests' / 'library', WORK, ignore=shutil.ignore_patterns('out'))
lumi('shapes: build', 'build', WORK / 'shapes')
said = lumi('shapes: header', 'header', WORK / 'shapes')
check('Describe' in said, 'shapes: what no other module can call is told', said)
lumi('orders: build', 'build', WORK / 'orders')
# its forms are checked as it is built, by itself
wrong = WORK / 'wrong'
shutil.copytree(ROOT / 'tests' / 'library' / 'orders', wrong, ignore=shutil.ignore_patterns('out'))
form = next(wrong.glob('*.form'))
form.write_text(form.read_text('utf-8-sig').replace('Caption = "Orders"', 'Caption = "Orders"\n  Capt1on = "x"'), 'utf-8')
done = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'build', str(wrong)], capture_output=True, cwd=WORK, env=ENVIRONMENT,
                      creationflags=FLAGS)
check(done.returncode != 0 and b'Capt1on' in done.stdout, 'orders: a wrong form is an error of the build', done.stdout)
shutil.rmtree(wrong)
lumi('host: build', 'build', WORK / 'host')

shapes = next(WORK.rglob('Shapes.dll'), None)
orders = next(WORK.rglob('Orders.ocx'), None)
host = next(WORK.rglob('Host.exe'), None)
if check(bool(shapes and orders and host), 'the files are there', (shapes, orders, host)):
    report = WORK / 'report.txt'
    check(on_own_desktop([str(host), str(report), str(shapes.parent), str(orders), *sys.argv[1:2]], WORK,
                         f"{shapes.parent};{ENVIRONMENT['PATH']}", 120), 'host: ends')
    lines = report.read_text(encoding='utf-8-sig').splitlines() if report.exists() else []
    check(bool(lines), 'host: a report')
    for line in lines:
        check(line.startswith('ok'), 'host: ' + line[5:])
    c_caller(shapes)
    csharp_caller(shapes)

print('LIBRARY FAILED: ' + ', '.join(failures) if failures else 'LIBRARY OK')
sys.exit(1 if failures else 0)
