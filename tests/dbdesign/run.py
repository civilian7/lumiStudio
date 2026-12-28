"""The connection window's test (DbDesignTest) on a desktop of its own: its windows and keys do not reach the user's.

Run: python -I tests/dbdesign/run.py [folder for pictures of the window]     (after: lumi build tests/dbdesign)

Prints the program's lines, "ok" or "FAIL"; its exit code is the program's."""

import ctypes
import msvcrt
import os
import subprocess
import sys
from ctypes import wintypes
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
EXE = ROOT / 'out' / 'tests' / 'dbdesign' / 'DbDesignTest.exe'
LOG = EXE.with_name('report.txt')
SECONDS = 240

user = ctypes.WinDLL('user32', use_last_error=True)
kernel = ctypes.WinDLL('kernel32', use_last_error=True)
user.CreateDesktopW.restype = wintypes.HANDLE
user.CreateDesktopW.argtypes = [wintypes.LPCWSTR, wintypes.LPCWSTR, wintypes.LPVOID, wintypes.DWORD, wintypes.DWORD,
                                wintypes.LPVOID]
user.CloseDesktop.argtypes = [wintypes.HANDLE]
kernel.SetHandleInformation.argtypes = [wintypes.HANDLE, wintypes.DWORD, wintypes.DWORD]
kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
kernel.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
kernel.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]


class StartupInfo(ctypes.Structure):
    _fields_ = [('cb', wintypes.DWORD), ('lpReserved', wintypes.LPWSTR), ('lpDesktop', wintypes.LPWSTR),
                ('lpTitle', wintypes.LPWSTR), ('place', wintypes.DWORD * 7), ('dwFlags', wintypes.DWORD),
                ('wShowWindow', wintypes.WORD), ('cbReserved2', wintypes.WORD), ('lpReserved2', wintypes.LPVOID),
                ('hStdInput', wintypes.HANDLE), ('hStdOutput', wintypes.HANDLE), ('hStdError', wintypes.HANDLE)]


class ProcessInformation(ctypes.Structure):
    _fields_ = [('hProcess', wintypes.HANDLE), ('hThread', wintypes.HANDLE), ('dwProcessId', wintypes.DWORD),
                ('dwThreadId', wintypes.DWORD)]


# the program runs on bin's packages and the drivers' DLLs
os.environ['PATH'] = os.pathsep.join([str(ROOT / 'bin'), str(ROOT / 'third_party' / 'win64'), os.environ.get('PATH', '')])
name = 'lumi-dbdesign-%d' % os.getpid()
desktop = user.CreateDesktopW(name, None, None, 0, 0x10000000, None)   # GENERIC_ALL
if not desktop:
    sys.exit('FAIL a desktop for the test: error %d' % ctypes.get_last_error())
code = wintypes.DWORD(1)
with open(LOG, 'wb') as log:
    output = msvcrt.get_osfhandle(log.fileno())
    kernel.SetHandleInformation(output, 1, 1)   # inherited
    start = StartupInfo(cb=ctypes.sizeof(StartupInfo), lpDesktop=name, dwFlags=0x100, hStdOutput=output, hStdError=output)
    made = ProcessInformation()
    line = ctypes.create_unicode_buffer(subprocess.list2cmdline([str(EXE)] + sys.argv[1:]))
    if not kernel.CreateProcessW(None, line, None, None, True, 0x08000000, None, None, ctypes.byref(start),
                                 ctypes.byref(made)):
        sys.exit('FAIL the program starts: error %d' % ctypes.get_last_error())
    late = kernel.WaitForSingleObject(made.hProcess, SECONDS * 1000) != 0
    if late:
        kernel.TerminateProcess(made.hProcess, 99)
        kernel.WaitForSingleObject(made.hProcess, 5000)
    kernel.GetExitCodeProcess(made.hProcess, ctypes.byref(code))
user.CloseDesktop(desktop)
sys.stdout.reconfigure(encoding='utf-8')
print(LOG.read_text(encoding='utf-8', errors='replace'), end='')
if late:
    print('FAIL the program ended within %d seconds' % SECONDS)
sys.exit(code.value)
