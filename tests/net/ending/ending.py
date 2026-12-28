"""Starts NetEnding, a program that uses the network packages, many times and counts how it ends:
     python -I tests/net/ending/ending.py [runs per way] [at once] [way...]
   Builds it first. Prints NET ENDING OK, exit code 0, when every run ended as it should. A line per way: runs, wrong
   ends by exit code, milliseconds from the last statement of the program until the process was gone (middle, the worst
   of a hundred, longest). Traces of access violations and the stacks of programs that hang are left in
   out/tests/net/ending/traces (addresses.py puts names to the former). Waits while more than 6,000 local ports are in
   TIME_WAIT. Five runs a way are for the regression suite; after a change of the end itself run some hundred."""
import collections, concurrent.futures, contextlib, ctypes, os, random, shutil, subprocess, sys, time

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import stacks

ROOT = os.path.abspath(os.path.join(here, '..', '..', '..'))
OUT = os.path.join(ROOT, 'out', 'tests', 'net', 'ending')
EXE = os.path.join(OUT, 'NetEnding.exe')

WAYS = 'none pool names http many idle halt tls ws server inside wsinside underway underwayhalt insidehalt kept late'.split()
# a thread of the program is in the layer, and somebody waits for it; the end comes after 0 to 80 ms
TASKS = 'task tasknever tasks taskuntil taskws taskfree taskserver joined joinednever mainwaitshalt startnever startuntil startagain delivered wsclosed'.split()
# a handler does not return: these take the whole second, and there are fewer of them
SLOW = 'stuck computing loading'.split()


def build(folder):
    """the project of a folder; the program ends here when it does not build"""
    made = subprocess.run([os.path.join(ROOT, 'bin', 'lumi.exe'), 'build', folder], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if made.returncode:
        sys.exit(made.stdout.decode('utf-8', 'replace')[-2000:] + '\n' + folder + ' does not build')


def new_traces(name):
    traces = os.path.join(OUT, name)
    shutil.rmtree(traces, ignore_errors=True)
    os.makedirs(traces)
    return traces


def environment(traces):
    """the packages are those of this checkout, and a listener stays on this PC"""
    return dict(os.environ, ENDING_TRACE=traces, LUMI_LOCAL_ONLY='1', PATH=os.path.join(ROOT, 'bin') + os.pathsep + os.environ['PATH'])


@contextlib.contextmanager
def server(exe, traces, faults):
    """the ports of a server in a process of its own"""
    name = os.path.join(traces, 'ports-%d.txt' % os.getpid())
    process = subprocess.Popen([exe, 'serve', name, '7200'], env=environment(traces))
    try:
        ports, until = [], time.time() + 20
        while len(ports) < 2 and time.time() < until:
            time.sleep(0.1)
            if os.path.exists(name):
                ports = open(name, encoding='utf-8-sig').read().split()
        yield ports
    finally:
        if os.path.exists(name):
            os.remove(name)
        try:
            process.wait(10)
        except subprocess.TimeoutExpired:
            process.kill()
        if process.wait():
            faults.append('the server ended with %X' % (process.returncode & 0xFFFFFFFF))


def finished(process, traces, seconds=5):
    """its output, or None when it hangs"""
    try:
        return process.communicate(timeout=seconds)[0]
    except subprocess.TimeoutExpired:
        with open(os.path.join(traces, 'hang-%d.txt' % process.pid), 'w') as file:
            stacks.show(process.pid, file=file)
        process.kill()
        process.communicate()


def one(exe, way, ports, traces):
    process = subprocess.Popen([exe, way, *ports, str(random.randint(0, 80))], env=environment(traces), stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    output = finished(process, traces)
    if output is None:
        return 'hangs', None, ''
    times = [ctypes.c_uint64() for _ in range(4)]
    ctypes.windll.kernel32.GetProcessTimes(ctypes.c_void_p(int(process._handle)), *map(ctypes.byref, times))
    ended = times[1].value
    words = output.split()
    took = (ended - int(words[0])) / 1e4 if words and words[0].isdigit() else None
    code = process.returncode & 0xFFFFFFFF
    # an access violation may be too late for the exit code
    trace = os.path.join(traces, '%d.txt' % process.pid)
    traced = os.path.exists(trace)
    if traced:
        # process ids come again
        os.replace(trace, os.path.join(traces, '%s-%d.txt' % (way, process.pid)))
    good = code == (7 if way.endswith('halt') else 0) and len(words) == 1 and not traced
    return 'good' if good else '%X' % code + (', traced' if traced else ''), took, output.decode('latin-1')


# looked at before each 50 runs: others on this PC need local ports too
def wait_for_ports():
    while subprocess.run(['netstat', '-an', '-p', 'tcp'], capture_output=True).stdout.count(b'TIME_WAIT') > 6000:
        time.sleep(5)


def main(runs=5, at_once=8, *ways):
    build(here)
    exe, traces, runs = EXE, new_traces('traces'), int(runs)
    faults, total = [], 0
    with server(exe, traces, faults) as ports, concurrent.futures.ThreadPoolExecutor(int(at_once)) as pool:
        for way in ways or WAYS + TASKS + SLOW:
            count = max(1, runs // 10) if way in SLOW and not ways else runs
            ends, took = collections.Counter(), []
            for start in range(0, count, 50):
                wait_for_ports()
                part = min(count - start, 50)
                for end, ms, output in pool.map(lambda _: one(exe, way, ports, traces), range(part)):
                    ends[end] += 1
                    if ms is not None:
                        took.append(ms)
                    if end != 'good' and ends[end] <= 2:
                        print('   ', end, repr(output[:300]))
            took.sort()
            total += count
            wrong = {end: number for end, number in ends.items() if end != 'good'}
            if wrong:
                faults.append(f'{way}: {wrong}')
            shown = '%.1f %.1f %.1f ms' % (took[len(took) // 2], took[len(took) * 99 // 100], took[-1]) if took else '-'
            print(f'{way}: {count} runs, wrong {wrong or 0}; {shown}', flush=True)
    print(f'{total} runs,', 'all good' if not faults else 'WRONG: ' + '; '.join(faults))
    print('NET ENDING', 'FAILED' if faults else 'OK')
    return 1 if faults else 0


if __name__ == '__main__':
    sys.exit(main(*sys.argv[1:]))
