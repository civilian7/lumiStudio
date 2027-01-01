"""The network layer in packages, and in a library, that are unloaded while the program goes on:
     python -I tests/net/ending/unload.py [rounds]
   Builds what it needs first. Prints NET UNLOAD OK, exit code 0, when all is well."""
import os, subprocess, sys

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
from ending import EXE, OUT, build, environment, finished, new_traces, server

rounds = sys.argv[1] if len(sys.argv) > 1 else '5'
for folder in ('', 'user', 'library', 'unload'):
    build(os.path.join(here, folder))
traces = new_traces('unloadtraces')
host = os.path.join(OUT, 'unload', 'NetUnload.exe')
package = os.path.join(OUT, 'user', 'netlayeruser.fpl')
library = os.path.join(OUT, 'library', 'NetEndingLibrary.dll')
PACKAGES = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(here))), 'redist', 'win64')
faults = []
with server(EXE, traces, faults) as ports:
    for name, words, keep in (('package', ['package', package, rounds], ''), ('each package', ['each', PACKAGES, rounds], ''), ('package, client kept', ['package', package, rounds], '1'),
                              *((f'library, way {way}', ['library', library, rounds, ports[0], way], '') for way in '012')):
        env = dict(environment(traces), ENDING_PORT=ports[0], ENDING_KEEP=keep)
        env['PATH'] = os.path.dirname(package) + os.pathsep + env['PATH']
        process = subprocess.Popen([host, *words], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        output = finished(process, traces, 120)
        last = output.decode('latin-1').split('\n')[-2].strip() if output else 'hangs'
        print(f'{name}: {last}', flush=True)
        # the threads of a package are ended; those of a library cannot be
        if output is None or process.returncode or 'FALSE' not in last or os.path.exists(os.path.join(traces, '%d.txt' % process.pid)) or name.startswith('package') and int(last.split()[2]) > 8:
            faults.append(name)
print('all good' if not faults else 'WRONG: ' + '; '.join(faults))
print('NET UNLOAD', 'FAILED' if faults else 'OK')
sys.exit(1 if faults else 0)
