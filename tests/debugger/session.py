"""A lumidbg session on tests\\debugger\\Debuggee: a breakpoint, a step into, the stack, steps over, the end.
Prints one line a check ("ok <name>" / "FAIL <name>: <detail>"); exit code = failures.

--wsl=<distribution>: the Linux program and the debugger built for Linux (bin\\linux64), started in that distribution."""
import os
import json, subprocess, sys, threading, queue
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WSL = next((a.split('=', 1)[1] for a in sys.argv[1:] if a.startswith('--wsl=')), '')
EXE = ROOT / 'out' / 'tests' / 'debugger' / ('linux64/Debuggee' if WSL else 'Debuggee.exe')
failures = 0


def in_wsl(path):
    path = str(path).replace('\\', '/')
    return '/mnt/' + path[0].lower() + path[2:]


# the debugger's command line up to its arguments; paths of Windows it takes as they are
LUMIDBG = ['wsl', '-d', WSL, '--exec', in_wsl(ROOT / 'bin' / 'linux64' / 'lumidbg')] if WSL else [str(ROOT / 'bin' / 'lumidbg.exe')]


def check(ok, name, detail=''):
    global failures
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ': ' + str(detail)), flush=True)
    if not ok:
        failures += 1


debugger = subprocess.Popen([*LUMIDBG, 'run', str(EXE)], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, text=True, encoding='utf-8', bufsize=1)
events = queue.Queue()
def read_events():
    try:
        for line in debugger.stdout:
            if line.strip():
                try:
                    events.put(json.loads(line))
                except ValueError:
                    events.put(line)
    except (OSError, ValueError):
        pass


threading.Thread(target=read_events, daemon=True).start()


def send(command):
    debugger.stdin.write(json.dumps(command) + '\n')
    debugger.stdin.flush()


def wait(kind, timeout=8 if WSL else 20):
    """the next event of this kind (others on the way are kept in the log)"""
    while True:
        try:
            event = events.get(timeout=timeout)
        except queue.Empty:
            return None
        log.append(event)
        if not isinstance(event, dict):
            continue
        if event.get('event') == kind or event.get('event') == 'exited' and kind != 'exited':
            return event


log = []
ready = wait('ready')
check(ready is not None and ready.get('event') == 'ready', 'debugger: the program waits at its start', log[-3:])
send({'cmd': 'break', 'file': 'Debuggee.pas', 'line': 18})
bp = wait('breakpoint')
check(bp and bp.get('verified') and bp.get('line') == 18, 'debugger: a breakpoint on a line', bp)
send({'cmd': 'continue'})
stop = wait('stopped')
check(stop and stop.get('reason') == 'breakpoint' and stop.get('line') == 18 and stop.get('file', '').endswith('Debuggee.pas'),
      'debugger: stops at the breakpoint', stop)
# the Threads window's Make Current: the stopped thread again, a thread that is not there refused
# a routine of the program called on the stopped thread (Evaluate's function calls): its result, a fifth
# argument on the stack, a raise told and undone; the program goes on as before (the steps below)
send({'cmd': 'call', 'routine': 'Twice', 'args': [21], 'id': 'twice'})
called = wait('call')
check(called and called.get('ok') and called.get('result') == '42' and called.get('routine', '').lower() == 'debuggee.twice',
      'debugger: a call into the program', called)
send({'cmd': 'call', 'routine': 'DebugTypes.WeightedSum', 'args': [1, 1, 1, 1, 2], 'id': 'sum'})
summed = wait('call')
check(summed and summed.get('result') == '20', 'debugger: a call with an argument on the stack', summed)
send({'cmd': 'call', 'routine': 'Failing', 'args': [7], 'id': 'fail'})
failed = wait('call')
check(failed and failed.get('ok') is False and 'EConvertError' in failed.get('error', '') and 'code 7' in failed.get('error', ''),
      'debugger: a call that raises', failed)
send({'cmd': 'call', 'routine': 'NoSuchRoutine', 'id': 'none'})
missing = wait('call')
check(missing and missing.get('ok') is False and 'no routine' in missing.get('error', ''), 'debugger: a call to no routine', missing)
send({'cmd': 'call', 'routine': 'Twice', 'args': [5], 'id': 'again'})
again = wait('call')
check(again and again.get('result') == '10', 'debugger: a call after a failed one', again)
send({'cmd': 'thread', 'id': (stop or {}).get('thread', 0)})
current = wait('current')
send({'cmd': 'thread', 'id': 1})
refused = wait('error')
check(current and current.get('thread') == (stop or {}).get('thread') and refused and 'no such thread' in refused.get('message', ''),
      'debugger: a thread made the current one', [current, refused])
send({'cmd': 'step'})
into = wait('stopped')
check(into and into.get('reason') == 'step' and into.get('line') in (9, 10, 11), 'debugger: step into the function', into)
send({'cmd': 'stack'})
stack = wait('stack')
lines = [f.get('line') for f in (stack or {}).get('frames', []) if f.get('known')]
check(stack and len(lines) >= 2 and lines[0] in (9, 10, 11) and 18 in lines, 'debugger: the call stack', lines)
routines = [f.get('routine', '') for f in (stack or {}).get('frames', [])]
check(routines and routines[0].lower().endswith('twice') and any(r.lower().startswith('debuggee.') for r in routines),
      "debugger: the call stack's routines", routines[:4])
modules = [f.get('module', '') for f in (stack or {}).get('frames', [])]
check(modules and modules[0].lower() == EXE.name.lower(), "debugger: the call stack's modules", modules[:4])
# another frame chosen: its locals (Delphi's call stack)
send({'cmd': 'locals', 'frame': 1})
caller = wait('locals')
check(caller and caller.get('frame') == 1 and caller.get('routine', '').lower() == 'main', "debugger: the caller frame's locals", caller)
steps = []
twice_locals = None
twice_stack = None
for _ in range(6):
    send({'cmd': 'next'})
    landed = wait('stopped')
    steps.append(landed and landed.get('line'))
    if landed and landed.get('line') == 11 and twice_locals is None:
        send({'cmd': 'locals'})
        twice_locals = wait('locals')
        send({'cmd': 'locals', 'frame': 1})
        caller_locals = wait('locals')
        send({'cmd': 'stack'})
        twice_stack = wait('stack')
    if not landed or landed.get('line') in (18, 19):
        break
check(steps and steps[-1] in (18, 19), 'debugger: steps over, back into the caller', steps)
# Delphi's call stack: a frame's arguments (Twice(1), past its first line)
arguments = ((twice_stack or {}).get('frames') or [{}])[0].get('arguments')
check(arguments and arguments[0].get('value') == '1', "debugger: the call stack's arguments", arguments)
values = {v['name']: v['value'] for v in (twice_locals or {}).get('variables', [])}
check(values.get('AValue') == '1' and values.get('Result') == '2' and len(values) == 2, "debugger: a routine's parameter and Result",
      twice_locals)
check(caller_locals and caller_locals.get('frame') == 1 and str(caller_locals.get('routine')).lower() == 'main', "debugger: the caller's frame",
      caller_locals)
send({'cmd': 'next'})
over_call = wait('stopped')
check(over_call and over_call.get('line') in (19, 20), 'debugger: a step over a line', over_call and over_call.get('line'))
send({'cmd': 'continue'})
raised = wait('stopped')
check(raised and raised.get('reason') == 'exception', 'debugger: stops at an exception', raised)
# the language exception's class and message (the event before the stop)
told = next((e for e in reversed(log) if isinstance(e, dict) and e.get('event') == 'exception'), {})
check(told.get('class') == 'Exception' and told.get('message') == 'on purpose', "debugger: a language exception's class and message", told)
# COM's own exception, raised before it and handled where it is: told, not stopped at
if not WSL:
    check(any(isinstance(e, dict) and e.get('code') == '$8001010D' for e in log), "debugger: COM's own exception passed by", log[-6:])
send({'cmd': 'stack'})
raised_stack = wait('stack')
raised_lines = [f.get('line') for f in (raised_stack or {}).get('frames', []) if f.get('known') and f.get('file', '').endswith('Debuggee.pas')]
check(raised_lines and raised_lines[0] == 22, 'debugger: the exception is raised on its line', raised_lines)
rtl_frames = [f.get('file') for f in (raised_stack or {}).get('frames', []) if f.get('known') and not f.get('file', '').endswith('Debuggee.pas')]
check(any(name.endswith('.inc') or name.endswith('.pp') for name in rtl_frames), "debugger: the RTL's frames with their lines", rtl_frames[:4])
# (the debuggee is one .exe - .lumiproj without runtimePackages: the RTL linked in, its frames in Debuggee.exe)
rtl_routines = [f.get('routine', '') for f in (raised_stack or {}).get('frames', [])
                if f.get('known') and not f.get('file', '').endswith('Debuggee.pas')]
check(any(rtl_routines), "debugger: the RTL's frames with their routines", rtl_routines[:4])
types_line = next(i + 1 for i, s in enumerate(open(ROOT / 'tests' / 'debugger' / 'DebugTypes.pas', encoding='utf-8'))
                  if 'Inc(Counter)' in s)
# a condition that does not hold on Debuggee's raise line (Total is 7): it runs past it
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': types_line})
wait('breakpoint')
count_line = next(i + 1 for i, line in enumerate(open(ROOT / 'tests' / 'debugger' / 'DebugTypes.pas', encoding='utf-8'))
                  if 'Ratio := 1.5' in line)
send({'cmd': 'runto', 'file': 'DebugTypes.pas', 'line': count_line})
at_cursor = wait('stopped')
check(at_cursor and at_cursor.get('reason') == 'cursor' and at_cursor.get('line') == count_line, 'debugger: runs to the cursor',
      at_cursor)
flag_line = count_line + 1
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': flag_line, 'condition': 'Count > 5'})
wait('breakpoint')
name_line = count_line + 2
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': name_line, 'condition': 'Count = 3'})
wait('breakpoint')
send({'cmd': 'continue'})
conditional = wait('stopped')
check(conditional and conditional.get('line') == name_line, 'debugger: a condition (one false, one true)', conditional)
# Delphi's breakpoint properties: one that does not stop but logs its message and a value, one whose pass count
# is not reached (it runs past both)
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': name_line + 1, 'break': False, 'log': 'kind next', 'eval': 'Count'})
wait('breakpoint')
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': name_line + 2, 'passCount': 2})
wait('breakpoint')
send({'cmd': 'continue'})
logged = wait('log')
check(logged and logged.get('text') == 'kind next' and logged.get('value') == 'Count = 3' and logged.get('line') == name_line + 1,
      "debugger: a breakpoint that logs, its expression's value", logged)
at_types = wait('stopped')
named = [e for e in log if isinstance(e, dict) and e.get('event') == 'threadname']
check(named and named[0].get('name') == 'types' and named[0].get('id') == (stop or {}).get('thread'), "debugger: a thread's name",
      named)
check(at_types and at_types.get('line') == types_line, 'debugger: stops in another unit (past no-break and pass count)', at_types)
send({'cmd': 'locals'})
shown_full = (wait('locals') or {}).get('variables', [])
shown = {v['name']: v['value'] for v in shown_full}
expected = {'Count': '3', 'Ratio': '1.5', 'Flag': 'True', 'Name': "'Seoul'", 'Kind': 'ckGreen', 'Point': '(X: 10; Y: 20)',
            'Box': "TBox(Width: 7; Title: 'box')", 'Numbers': '(1, 2, 3)', 'Letter': "'L'",
            'List': '(5, 6)'}
wrong = {k: shown.get(k) for k, v in expected.items() if shown.get(k) != v}
check(not wrong, 'debugger: locals of each kind', (wrong, shown))
when = next((v for v in shown_full if v['name'] == 'When'), {})
check(when.get('type') == 'TDateTime' and when.get('value') == '45351.5', 'debugger: a TDateTime with its type name (the visualizer)', when)
threads_own = {}
for expr in ('Asked', 'Corner.Y', 'Asked + 1'):
    send({'cmd': 'eval', 'expr': expr, 'id': expr})
    threads_own[expr] = (wait('value') or {}).get('value')
check(threads_own == {'Asked': '17', 'Corner.Y': '18', 'Asked + 1': '18'}, "debugger: a threadvar's value in the stopped thread", threads_own)
results = {}
for expr in ('Counter', 'Box.Title', 'Point.Y', 'Numbers[2]', 'Total', 'Nothing', 'List[1]'):
    send({'cmd': 'eval', 'expr': expr, 'id': expr})
    answer = wait('value')
    results[expr] = answer and (answer.get('value') if answer.get('ok') else 'error:' + answer.get('error', ''))
check(results.get('Counter') == '41' and results.get('Box.Title') == "'box'" and results.get('Point.Y') == '20' and
      results.get('Numbers[2]') == '3' and results.get('Total') == '7' and str(results.get('Nothing')).startswith('error:') and results.get('List[1]') == '6',
      'debugger: evaluates names, fields, elements, globals of other units', results)
# Evaluate with function calls: methods (from the object's own class), a getter property (Get + its name), a
# field property, string arguments and results, a real result, a routine with a variable for its argument, the
# RTL's methods; errors told; without "calls" nothing is called
called = {}
call_exprs = ('Box.Area(3)', 'Box.Doubled', 'Box.Wide', "Box.Caption('my ')", 'Box.Half', "Greeting('Kim', 2)",
              'Twice(Box.Width)', 'Strings.Count', "Strings.IndexOf('beta')", 'Owner.ComponentCount', 'Box.Area(1, 2)',
              'Box.Nope', 'Items.Count')
for expr in call_exprs:
    send({'cmd': 'eval', 'expr': expr, 'id': expr, 'calls': True})
    answer = wait('value')
    called[expr] = answer and (answer.get('value') if answer.get('ok') else 'error:' + answer.get('error', ''))
expected = {'Box.Area(3)': '21', 'Box.Doubled': '14', 'Box.Wide': '7', "Box.Caption('my ')": "'my box'", 'Box.Half': '3.5',
            "Greeting('Kim', 2)": "'hi Kim hi Kim '", 'Twice(Box.Width)': '14', 'Strings.Count': '2',
            "Strings.IndexOf('beta')": '1', 'Owner.ComponentCount': '0', 'Items.Count': '1'}
wrong_calls = {k: (called.get(k), v) for k, v in expected.items() if called.get(k) != v}
check(not wrong_calls, 'debugger: Evaluate with function calls', wrong_calls or called)
check(str(called.get('Box.Area(1, 2)')).startswith('error:') and 'takes 1' in called['Box.Area(1, 2)'] and
      'no method or property' in str(called.get('Box.Nope')), 'debugger: a call that does not fit is told', called)
# published properties read by getters: from the RTTI, whatever the getter is called; without calls it is said, not
# the value of an ancestor's property of the same name
getters = {}
for expr, calls in (('Shown.Text', True), ('Shown.Size', True), ('Shown.Second', True), ('Shown.Text', False)):
    send({'cmd': 'eval', 'expr': expr, 'id': expr, 'calls': calls})
    answer = wait('value')
    getters[expr, calls] = answer and (answer.get('value') if answer.get('ok') else 'error:' + answer.get('error', ''))
check(getters['Shown.Text', True] == "'<Label1>'" and getters['Shown.Size', True] == '5' and getters['Shown.Second', True] == '20' and
      'read by a function' in str(getters['Shown.Text', False]), 'debugger: published properties read by getters', getters)
# reals (XMM registers, a fifth on the stack, a Single, a variable to a real), records as results (in RAX, through
# a hidden pointer) and as const arguments (by reference), a var argument (the variable changed, then put back)
more = {}
for expr in ('Scaled(2.5, 4)', 'Scaled(Ratio, 2)', 'Mixed(1, 2, 3, 4, 5)', 'MakePoint(3, 4)', 'MakeTriple(5)',
             'PointSum(Point)', 'MoveBy(Point, 5)', 'Point.X', 'MoveBy(Point, -5)', 'PointSum(5)', 'TripleSum(Triple)', 'Bump(Count, 2)', 'Count', 'Bump(Count, -2)'):
    send({'cmd': 'eval', 'expr': expr, 'id': expr, 'calls': True})
    answer = wait('value')
    more[expr] = answer and (answer.get('value') if answer.get('ok') else 'error:' + answer.get('error', ''))
expected_more = {'Scaled(2.5, 4)': '10', 'Scaled(Ratio, 2)': '3', 'Mixed(1, 2, 3, 4, 5)': '54321',
                 'MakePoint(3, 4)': '(X: 3; Y: 4)', 'MakeTriple(5)': '(X: 5; Y: 6; Z: 7)', 'TripleSum(Triple)': '6',
                 'PointSum(Point)': '30', 'MoveBy(Point, 5)': '15', 'Point.X': '15', 'MoveBy(Point, -5)': '10',
                 'Count': '5'}
wrong_more = {k: (more.get(k), v) for k, v in expected_more.items() if more.get(k) != v}
check(not wrong_more, 'debugger: calls with reals, records and a var argument', wrong_more or more)
# a record of 8 bytes: in a register as const, by reference as var (above); a number is no record
check(str(more.get('PointSum(5)')).startswith('error:') and 'a variable' in more['PointSum(5)'],
      'debugger: a number for a record argument is told', more.get('PointSum(5)'))
send({'cmd': 'eval', 'expr': 'Box.Area(3)', 'id': 'nocalls'})
nocalls = wait('value')
check(nocalls and nocalls.get('ok') is False, 'debugger: no calls unless asked (tooltips)', nocalls)
# the trees: a record's fields, an object's, a static and a dynamic array's elements, each with its expression
members = {}
for expr in ('Point', 'Box', 'Numbers', 'List', 'Count'):
    send({'cmd': 'members', 'expr': expr, 'id': expr})
    answer = wait('members')
    members[expr] = [(m['name'], m['expr'], m['value']) for m in (answer or {}).get('items', [])] if answer and answer.get('ok') else 'error'
expandable = {v['name']: v.get('expandable') for v in (shown_full or [])}
check(members.get('Point') == [('X', 'Point.X', '10'), ('Y', 'Point.Y', '20')] and
      members.get('Box') == [('Width', 'Box.Width', '7'), ('Title', 'Box.Title', "'box'")] and
      members.get('Numbers') == [('[0]', 'Numbers[0]', '1'), ('[1]', 'Numbers[1]', '2'), ('[2]', 'Numbers[2]', '3')] and
      members.get('List') == [('[0]', 'List[0]', '5'), ('[1]', 'List[1]', '6')] and members.get('Count') == [] and
      expandable.get('Point') and expandable.get('Box') and expandable.get('List') and not expandable.get('Count') and
      not expandable.get('Name'), 'debugger: members (the variables trees)', (members, expandable))
# the visualizers: a string list's count and strings (its strings first among its members), a list's count, a
# component's name, a Variant's value by its kind (not expandable)
send({'cmd': 'members', 'expr': 'Strings', 'id': 'Strings'})
string_items = [(m['name'], m['value']) for m in ((wait('members') or {}).get('items') or [])[:2]]
visualized = {k: shown.get(k) for k in ('Strings', 'Items', 'Owner', 'Value', 'Text', 'Nothing_')}
check(visualized == {'Strings': "TStringList(Count: 2; 'alpha', 'beta')", 'Items': 'TList(Count: 1)',
                     'Owner': "TComponent(Name: 'Main')", 'Value': '42', 'Text': "'hi'", 'Nothing_': 'Null'} and
      string_items == [('[0]', "'alpha'"), ('[1]', "'beta'")] and not expandable.get('Value'),
      'debugger: visualizers (a string list, a list, a component, a Variant)', (visualized, string_items))
changed = {}
for expr, value in (('Count', '9'), ('Kind', 'ckBlue'), ('Flag', 'False'), ('Ratio', '2.25'), ('Name', "'x'")):
    send({'cmd': 'set', 'expr': expr, 'value': value, 'id': expr})
    answer = wait('value')
    changed[expr] = answer and (answer.get('value') if answer.get('ok') else 'error')
check(changed == {'Count': '9', 'Kind': 'ckBlue', 'Flag': 'False', 'Ratio': '2.25', 'Name': 'error'},
      'debugger: changes values (not a string)', changed)
# a data breakpoint on Counter: Inc(Counter) (the line it stopped on) writes it - it stops there
send({'cmd': 'watch', 'expr': 'Counter'})
armed = wait('watch')
send({'cmd': 'continue'})
watched = wait('stopped')
check(armed and armed.get('ok') and armed.get('size') == 4 and watched and watched.get('reason') == 'watch' and
      watched.get('line') in (types_line, types_line + 1), 'debugger: a data breakpoint', (armed, watched))
send({'cmd': 'watch', 'expr': 'Counter', 'clear': True})
wait('watch')
# in a method: Self's fields by their own names (Delphi: Width for Self.Width), a local still first
area_line = next(i + 1 for i, line in enumerate(open(ROOT / 'tests' / 'debugger' / 'DebugTypes.pas', encoding='utf-8'))
                 if 'Result := Width * AHeight;' in line)
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': area_line})
wait('breakpoint')
send({'cmd': 'continue'})
in_method = wait('stopped')
implicit = {}
for expr in ('Width', 'Title', 'AHeight', 'Self.Width'):
    send({'cmd': 'eval', 'expr': expr, 'id': expr})
    answer = wait('value')
    implicit[expr] = answer and (answer.get('value') if answer.get('ok') else 'error')
check(in_method and in_method.get('line') == area_line and
      implicit == {'Width': '7', 'Title': "'box'", 'AHeight': '0', 'Self.Width': '7'},
      "debugger: in a method, Self's fields by their names", (in_method, implicit))
send({'cmd': 'clear', 'file': 'DebugTypes.pas', 'line': area_line})
send({'cmd': 'out'})
wait('stopped')
send({'cmd': 'out'})
returned = wait('stopped')
check(returned and returned.get('file', '').endswith('Debuggee.pas') and returned.get('line') in (27, 28), 'debugger: runs until the routine returns',
      returned)
# an address breakpoint (Delphi's): line 30's code address - the line table's plus the load offset the first stop
# shows (line 18's address there against the table's) - stops there; cleared, it is gone
def table_address(line):
    told = subprocess.run([*LUMIDBG, 'lines', str(EXE), 'Debuggee.pas:%d' % line],
                          capture_output=True, text=True).stdout
    return int(json.loads(told)['addresses'][0].lstrip('$'), 16)
offset = int((stop or {}).get('address', '$0').lstrip('$'), 16) - table_address(18)
line30 = table_address(30) + offset
send({'cmd': 'breakAddress', 'address': '$%X' % line30})
address_set = wait('breakpoint')
send({'cmd': 'continue'})
address_stop = wait('stopped')
send({'cmd': 'clearAddress', 'address': '$%X' % line30})
send({'cmd': 'breakAddress', 'address': 'nowhere'})
address_refused = wait('error')
check(address_set and address_set.get('verified') and address_set.get('line') == 30 and address_stop and
      address_stop.get('reason') == 'breakpoint' and address_stop.get('line') == 30 and address_refused and
      'an address' in address_refused.get('message', ''), 'debugger: an address breakpoint',
      (address_set, address_stop, address_refused))
# a call past its time limit: it ends when the program runs on (its late answer), the program as before
send({'cmd': 'call', 'routine': 'Slow', 'args': [2000], 'timeout': 300, 'id': 'slow'})
slow = wait('call')
check(slow and slow.get('ok') is False and 'no answer' in slow.get('error', ''), 'debugger: a call past its time limit', slow)
send({'cmd': 'call', 'routine': 'Twice', 'args': [3], 'id': 'busy'})
busy = wait('call')
check(busy and busy.get('ok') is False and 'earlier call' in busy.get('error', ''), 'debugger: no call while an earlier one goes on', busy)
send({'cmd': 'next'})
refused_step = wait('error')
check(refused_step and 'earlier call' in refused_step.get('message', ''), 'debugger: no step while a call goes on', refused_step)
send({'cmd': 'continue'})
end = wait('exited')
check(end and end.get('code') == 7, 'debugger: the program runs to its end', end)
late = [e for e in log if isinstance(e, dict) and e.get('event') == 'call' and e.get('late')]
check(late and late[0].get('id') == 'slow' and late[0].get('result') == '2000', 'debugger: a late call ends when the program runs', late)
output = ''.join(e.get('text', '') for e in log if isinstance(e, dict) and e.get('event') == 'output')
modules = [e.get('path', '') for e in log if isinstance(e, dict) and e.get('event') == 'module']
check(any(m.lower().endswith('libc.so.6' if WSL else 'kernel32.dll') for m in modules) and not any(m.lower().endswith('.fpl') for m in modules),
      'debugger: the modules it loads', modules[:6])
check('7' in output, "debugger: the program's output as events", output)
try:
    debugger.wait(timeout=10)
except subprocess.TimeoutExpired:
    debugger.kill()

# a pause: the program waits three seconds (--wait); "pause" stops it, "continue" lets it end
paused_run = subprocess.Popen([*LUMIDBG, 'run', str(EXE), '--wait'], stdin=subprocess.PIPE,
                              stdout=subprocess.PIPE, text=True, encoding='utf-8', bufsize=1)
debugger = paused_run
events = queue.Queue()
threading.Thread(target=read_events, daemon=True).start()
wait('ready')
# Delphi's module load breakpoint: imm32.dll (Linux: libpthread) is loaded after the start (it stops there, then runs on)
send({'cmd': 'modulebreak', 'name': 'libpthread.so.0' if WSL else 'IMM32.DLL'})
wait('modulebreak')
send({'cmd': 'continue'})
loaded = wait('stopped')
check(loaded and loaded.get('reason') == 'module', 'debugger: a module load breakpoint', loaded)
send({'cmd': 'continue'})
wait('stopped')                    # the exception
send({'cmd': 'continue'})
import time
time.sleep(1)
send({'cmd': 'pause'})
paused = wait('stopped')
check(paused and paused.get('reason') == 'pause', 'debugger: a pause', paused)
send({'cmd': 'continue'})
paused_end = wait('exited')
check(paused_end and paused_end.get('code') == 7, 'debugger: runs on after a pause', paused_end)
try:
    paused_run.wait(timeout=10)
except subprocess.TimeoutExpired:
    paused_run.kill()

# Delphi's Find Error: a run-time error's address (the program's own) back to its line
line_info = json.loads(subprocess.run([*LUMIDBG, 'lines', str(EXE), 'Debuggee.pas:18'], capture_output=True,
                                      text=True, encoding='utf-8', errors='replace').stdout.splitlines()[0])
error_address = line_info['addresses'][0]
found = json.loads(subprocess.run([*LUMIDBG, 'where', str(EXE), '=' + error_address], capture_output=True,
                                  text=True, encoding='utf-8', errors='replace').stdout.splitlines()[0])
check(found.get('line') == 18 and found.get('file', '').endswith('Debuggee.pas'), 'debugger: an error address to its line', found)

# Delphi's Debug spawned processes (LUMIDBG_CHILDREN=1): the program starts itself again (--spawn); the breakpoint
# stops in the child too, its values its own, then both end
child_env = dict(os.environ, LUMIDBG_CHILDREN='1')
spawn_run = subprocess.Popen([*LUMIDBG, 'run', str(EXE), '--spawn'], stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE, text=True, encoding='utf-8', errors='replace', bufsize=1, env=child_env)
debugger = spawn_run
events = queue.Queue()
log = []
threading.Thread(target=read_events, daemon=True).start()
started = wait('started')
wait('ready')
send({'cmd': 'break', 'file': 'Debuggee.pas', 'line': 18})
wait('breakpoint')
send({'cmd': 'continue'})
parent_stop = wait('stopped')
check(parent_stop and parent_stop.get('line') == 18 and parent_stop.get('process') == (started or {}).get('process'),
      'debugger: children - the program stops first', parent_stop)
if WSL:
    # Linux: a child is let go of, the breakpoint's byte in its copy of the memory put back: it runs to its end
    child_output, spawn_end = '', None
    for _ in range(6):
        send({'cmd': 'continue'})
        spawn_end = wait('stopped')
        if spawn_end is None or spawn_end.get('event') == 'exited':
            break
    child_output = ''.join(e.get('text', '') for e in log if isinstance(e, dict) and e.get('event') == 'output')
    check(spawn_end and spawn_end.get('code') == 7 and child_output.count('on purpose') == 2,
          'debugger: children - a child runs without the debugger', [spawn_end, child_output])
else:
    child_stop = None
    for _ in range(6):
        send({'cmd': 'continue'})
        landed = wait('stopped')
        if not landed:
            break
        if landed.get('process') != (started or {}).get('process') and landed.get('reason') == 'breakpoint':
            child_stop = landed
            break
    created = [e for e in log if isinstance(e, dict) and e.get('event') == 'process' and e.get('state') == 'created']
    check(any(e.get('path', '').lower().endswith('debuggee.exe') for e in created), 'debugger: children - a child process told', created)
    check(child_stop and child_stop.get('line') == 18, 'debugger: children - a breakpoint stops in the child', child_stop)
    send({'cmd': 'eval', 'expr': 'Total', 'id': 'child'})
    child_value = wait('value')
    check(child_value and child_value.get('value') == '1', "debugger: children - the child's value", child_value)
    spawn_end = None
    for _ in range(6):
        send({'cmd': 'continue'})
        event = wait('stopped')
        if event is None or event.get('event') == 'exited':
            spawn_end = event
            break
    ended = [e for e in log if isinstance(e, dict) and e.get('event') == 'process' and e.get('state') == 'exited']
    check(spawn_end and spawn_end.get('code') == 7 and any(e.get('code') == 7 for e in ended), 'debugger: children - both end', [ended, spawn_end])
try:
    spawn_run.wait(timeout=10)
except subprocess.TimeoutExpired:
    spawn_run.kill()

# a run to a line without code refused with the program where it was; Trace to Next Source Line from the program's begin
debugger = subprocess.Popen([*LUMIDBG, 'run', str(EXE)], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, text=True, encoding='utf-8', bufsize=1)
events = queue.Queue()
log = []
threading.Thread(target=read_events, daemon=True).start()
wait('ready')
send({'cmd': 'runto', 'file': 'Debuggee.pas', 'line': 90})
refused = wait('error')
check(refused and refused.get('stopped') is True, 'debugger: a run to no line refused, still stopped', refused)
send({'cmd': 'runto', 'file': 'Debuggee.pas', 'line': 16})
at_begin = wait('stopped')
check(at_begin and at_begin.get('line') == 16, "debugger: a run to the program's begin", at_begin)
next_lines = []
for _ in range(3):
    send({'cmd': 'nextline', 'folder': str(ROOT / 'tests' / 'debugger')})
    landed = wait('stopped')
    next_lines.append(landed and landed.get('line'))
check(next_lines[:2] == [17, 18] and next_lines[2] in (9, 10), 'debugger: trace to the next source line', next_lines)
types_source = (ROOT / 'tests' / 'debugger' / 'DebugTypes.pas').read_text(encoding='utf-8').splitlines()
sort_line = next(i + 1 for i, line in enumerate(types_source) if 'Pointers.Sort(' in line)
compare_begin = next(i + 2 for i, line in enumerate(types_source) if line.startswith('function CompareBack'))
send({'cmd': 'runto', 'file': 'DebugTypes.pas', 'line': sort_line})
at_sort = wait('stopped')
while at_sort and at_sort.get('reason') == 'exception':
    send({'cmd': 'runto', 'file': 'DebugTypes.pas', 'line': sort_line})
    at_sort = wait('stopped')
send({'cmd': 'nextline', 'folder': str(ROOT / 'tests' / 'debugger')})
called_back = wait('stopped')
check(at_sort and at_sort.get('line') == sort_line and called_back and called_back.get('line') == compare_begin,
      'debugger: trace to the next source line, into a routine called back', [at_sort, called_back])
send({'cmd': 'stop'})
try:
    debugger.wait(timeout=10)
except subprocess.TimeoutExpired:
    debugger.kill()
# a step over that line: to the next one, once
debugger = subprocess.Popen([*LUMIDBG, 'run', str(EXE)], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, text=True, encoding='utf-8', bufsize=1)
events = queue.Queue()
log = []
threading.Thread(target=read_events, daemon=True).start()
wait('ready')
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': sort_line})
send({'cmd': 'continue'})
stop = wait('stopped')
while stop and stop.get('reason') == 'exception':
    send({'cmd': 'continue'})
    stop = wait('stopped')
send({'cmd': 'next'})
over = wait('stopped')
check(over and over.get('line') == sort_line + 1, 'debugger: a step over a line with a temporary', over)
send({'cmd': 'stop'})
try:
    debugger.wait(timeout=10)
except subprocess.TimeoutExpired:
    debugger.kill()
# operators in an expression, and in a breakpoint's condition (both sides, brackets, an enumeration's value by its name)
debugger = subprocess.Popen([*LUMIDBG, 'run', str(EXE)], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, text=True, encoding='utf-8', bufsize=1)
events = queue.Queue()
log = []
threading.Thread(target=read_events, daemon=True).start()
wait('ready')
bump_line = next(i + 1 for i, line in enumerate(types_source) if line.strip() == 'Bump(Count, 0);')
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': bump_line - 1, 'condition': '(Count > 1) and (Box.Width = 8)'})
send({'cmd': 'break', 'file': 'DebugTypes.pas', 'line': bump_line, 'condition': "(Kind = ckGreen) and ((Box.Width - 1) * 2 = 12) and not (Name = 'x')"})
send({'cmd': 'continue'})
stop = wait('stopped')
while stop and stop.get('reason') == 'exception':
    send({'cmd': 'continue'})
    stop = wait('stopped')
check(stop and stop.get('line') == bump_line, "debugger: a condition's operators", stop)
wrong = []
for text, expected in {'1 + 2 * 3': '7', '(1 + 2) * 3': '9', '-Box.Width + 10': '3', 'Box.Width / 2': '3.5', 'Box.Width div 2': '3',
                       'Box.Width mod 4 = 3': 'True', 'List[0] + List[1]': '11', "Name + '!'": "'Seoul!'", 'Point.Y > Point.X': 'True',
                       'Kind = ckGreen': 'True', 'Kind <> ckGreen': 'False', '$10 or 1': '17', '1 shl 4': '16', 'not (Count = Count)': 'False',
                       '(Count = Count) or (NoSuch > 1)': 'True', "'it''s' = 'it''s'": 'True', 'Box <> nil': 'True', 'Box = nil': 'False', 'nil = nil': 'True',
                       'Box.Width div 0': None, 'Box.Width + NoSuch': None, 'Box.Width +': None, "Name + 1": None}.items():
    send({'cmd': 'eval', 'expr': text, 'id': 'calc'})
    answer = wait('value') or {}
    if (answer.get('value') if answer.get('ok') else None) != expected:
        wrong.append([text, answer.get('value'), answer.get('error')])
check(not wrong, 'debugger: operators in an expression', wrong)
send({'cmd': 'eval', 'expr': 'Debuggee.Twice(4) + 1', 'id': 'calls', 'calls': True})
with_call = wait('value')
check(with_call and with_call.get('value') == '9', 'debugger: a call within an expression', with_call)
send({'cmd': 'stop'})
try:
    debugger.wait(timeout=10)
except subprocess.TimeoutExpired:
    debugger.kill()
# the profiler: a wait counted for the system's module by its name (--wait: Sleep(3000)); on Linux the RTL makes
# the system call itself
profile = subprocess.Popen([*LUMIDBG, 'profile', str(EXE), '--wait'], stdin=subprocess.PIPE,
                           stdout=subprocess.PIPE, text=True, encoding='utf-8', errors='replace')
try:
    profiled = profile.stdout.read()  # its input stays open: the end of it ends the debugger
finally:
    profile.stdin.close()
    profile.wait(timeout=10)
sampled = [json.loads(line) for line in profiled.splitlines() if line.startswith('{') and '"profile"' in line]
top = next((e for e in sampled if e.get('kind') == 'routine'), {})
check(top.get('name', '').lower() == ('fpsyscall' if WSL else 'ntdll.dll'), "debugger: the profiler names the system's module", top)
sys.exit(failures)
