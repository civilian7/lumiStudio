"""Shows where the threads of a program that hangs are:  python -I tests/net/ending/stacks.py <process id> [words]
   There is no unwinding: whatever on a stack looks like an address in a module is shown, so some of it is old."""
import ctypes, os, sys
from ctypes import wintypes

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from addresses import name_of

kernel = ctypes.WinDLL('kernel32', use_last_error=True)
HANDLE, U64 = ctypes.c_void_p, ctypes.c_uint64
kernel.OpenProcess.restype = kernel.OpenThread.restype = kernel.CreateToolhelp32Snapshot.restype = HANDLE
for call in (kernel.ReadProcessMemory, kernel.GetThreadContext, kernel.SuspendThread, kernel.ResumeThread,
             kernel.Thread32First, kernel.Thread32Next, kernel.K32EnumProcessModules, kernel.K32GetModuleFileNameExW,
             kernel.K32GetModuleInformation, kernel.CloseHandle):
    call.argtypes = None


class ThreadEntry(ctypes.Structure):
    _fields_ = [(n, wintypes.DWORD) for n in 'size usage thread process priority delta flags'.split()]


class ModuleInfo(ctypes.Structure):
    _fields_ = [('base', ctypes.c_void_p), ('size', wintypes.DWORD), ('entry', ctypes.c_void_p)]


def show(pid, words=400, most=14, file=None):
    process = HANDLE(kernel.OpenProcess(0x1F0FFF, False, pid))
    handles, needed = (ctypes.c_void_p * 512)(), wintypes.DWORD()
    kernel.K32EnumProcessModules(process, handles, ctypes.sizeof(handles), ctypes.byref(needed))
    modules = []
    for handle in handles[:needed.value // 8]:
        name, info = ctypes.create_unicode_buffer(300), ModuleInfo()
        kernel.K32GetModuleFileNameExW(process, HANDLE(handle), name, 300)
        kernel.K32GetModuleInformation(process, HANDLE(handle), ctypes.byref(info), ctypes.sizeof(info))
        # the program may be ending just now
        if info.base:
            modules.append((info.base, info.base + info.size, *os.path.split(name.value)))

    def text(address):
        for low, high, folder, name in modules:
            if low + 0x1000 <= address < high:
                return name_of(folder, name, address - low) if 'windows' not in folder.lower() else f'{name}+{address - low:X}'

    snapshot = HANDLE(kernel.CreateToolhelp32Snapshot(4, 0))
    entry, seen = ThreadEntry(), {}
    entry.size = ctypes.sizeof(entry)
    more = kernel.Thread32First(snapshot, ctypes.byref(entry))
    first = True
    while more:
        if entry.process == pid:
            thread = HANDLE(kernel.OpenThread(0x1FFFFF, False, entry.thread))
            kernel.SuspendThread(thread)
            buffer = (ctypes.c_ubyte * (0x4D0 + 16))()
            at = (ctypes.addressof(buffer) + 15) & ~15
            ctypes.c_uint32.from_address(at + 0x30).value = 0x10000B
            kernel.GetThreadContext(thread, ctypes.c_void_p(at))
            stack, pointer = (U64 * words)(), U64.from_address(at + 0x98).value
            for i in range(0, words, 50):
                kernel.ReadProcessMemory(process, ctypes.c_void_p(pointer + 8 * i), ctypes.byref(stack, 8 * i), ctypes.c_size_t(400), None)
            kernel.ResumeThread(thread)
            lines = [text(U64.from_address(at + 0xF8).value)] + [text(value) for value in stack]
            lines = tuple(line for line in lines if line)[:40 if first else most]
            seen.setdefault(lines, []).append(entry.thread)
            first = False
        more = kernel.Thread32Next(snapshot, ctypes.byref(entry))
    for lines, threads in seen.items():
        print(len(threads), 'threads,', threads[0], *lines, sep='\n    ', file=file)


if __name__ == '__main__':
    show(int(sys.argv[1]), *map(int, sys.argv[2:3]))
