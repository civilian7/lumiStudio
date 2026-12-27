"""lumi tests: no way for a test not to run, or to look at nothing, without a word of it.

Projects written here fail in each way there is; the check is that lumi tests says so. The rules themselves have
tests of their own (tests/testing/attributes, tests/testing/windows). Prints UNIT TESTS OK, exit code 0, when every
check passes."""

import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'unittests-work'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:900]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments, folder=WORK):
    run = subprocess.run([str(LUMI), 'tests', str(folder), '--json', *arguments], capture_output=True, timeout=300)
    text = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    try:
        result = json.loads(text[-1])
    except (IndexError, ValueError):
        return run.returncode, [], '\n'.join(text)
    return run.returncode, result['diagnostics'], result


def project(tests, uses='LumiTests, System.SysUtils', program_uses='LumiTests, SomeTests', extra=None, settings=None):
    """a test project: `tests` the unit's text from its interface's types on"""
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    (WORK / 'Some.lumiproj').write_text(json.dumps({'main': 'Some.fpr', 'paths': ['.'], **(settings or {})}), 'utf-8')
    (WORK / 'Some.fpr').write_text(f'program Some;\n{{$APPTYPE CONSOLE}}\nuses\n  {program_uses};\nbegin\n  RunTests;\nend.\n', 'utf-8')
    (WORK / 'SomeTests.pas').write_text(f'unit SomeTests;\ninterface\nuses\n  {uses};\n{tests}\nend.\n', 'utf-8')
    for name, text in (extra or {}).items():
        (WORK / name).write_text(text, 'utf-8')


def one_class(members, bodies, registration='RegisterTests([TSomeTests]);', attributes='[Tests]'):
    """a unit of one class; bodies: {'procedure Name': 'statements'}"""
    text = f'type\n  {attributes}\n  TSomeTests = class\n  public\n{members}\n  end;\nimplementation\n'
    for heading, body in bodies.items():
        text += re.sub(r'^((?:class )?\w+) ', r'\1 TSomeTests.', heading) + f';\nbegin\n  {body}\nend;\n'
    return text + 'initialization\n  ' + registration


def says(diagnostics, *words, severity='error', code=None):
    return any(all(word in d['message'] for word in words) and d['severity'] == severity and (code is None or d['code'] == code)
               for d in diagnostics)


def lines_of(diagnostics, word):
    return [(Path(d['file']).name, d['line']) for d in diagnostics if word in d['message']]


def line_with(text):
    for number, line in enumerate((WORK / 'SomeTests.pas').read_text('utf-8').splitlines(), 1):
        if text in line:
            return number
    return 0


GOOD = {'procedure Good': 'Check.IsTrue(True);'}
GOOD_MEMBER = '    [Test] procedure Good;\n'

# --- what fails, and where ---
project(one_class(GOOD_MEMBER + '    [Test] procedure Bad;\n    [Test] procedure Many;\n    [Test] procedure Raises;\n'
                  '    [Test] procedure Parts;',
                  {**GOOD, 'procedure Bad': 'Check.Equal(3, 4); // bad',
                   'procedure Many': 'Check.All(procedure begin\n  Check.Equal(1, 2); // many 1\n  Check.Equal(3, 4); // many 2\nend);',
                   'procedure Raises': "StrToInt('x'); // raises",
                   'procedure Parts': "Test.Run('one', procedure begin Check.Equal(5, 6); end); // parts\n  "
                                      "Test.Run('two', procedure begin Check.Equal(7, 8); end); // parts too"}))
code, found, result = lumi()
check(code == 3 and says(found, 'TSomeTests.Bad failed: expected 3 but was 4', '// bad'), 'a check that fails: its values and its line', result)
check(lines_of(found, 'TSomeTests.Bad') == [('SomeTests.pas', line_with('// bad'))], 'the line of the check', found)
check(lines_of(found, 'TSomeTests.Many') == [('SomeTests.pas', line_with('// many 1')), ('SomeTests.pas', line_with('// many 2'))],
      'Check.All: a message for each at its line', found)
check(says(found, 'TSomeTests.Raises raised: EConvertError', 'raised in System.SysUtils') and
      lines_of(found, 'TSomeTests.Raises') == [('SomeTests.pas', line_with('// raises'))], "an exception: the test's line, and where it came from", found)
check(says(found, 'TSomeTests.Parts', 'one: expected 5') and says(found, 'TSomeTests.Parts', 'two: expected 7'),
      'Test.Run: the parts after a failed one run too', found)
check(not any('TSomeTests.Good' in d['message'] for d in found), 'the one that passes says nothing', found)

# --- registered, or not ---
project(one_class(GOOD_MEMBER, GOOD, registration=''))
code, found, result = lumi()
check(code == 3 and says(found, 'no test'), 'no class registered: not a success', result)
check(says(found, 'RegisterTests([TSomeTests]) is missing', severity='warning', code='LUMI4021'), 'and the build says which', found)

project(one_class('    procedure TestNothing;', {'procedure TestNothing': ''}))
code, found, result = lumi()
check(code == 3 and says(found, 'NoTests'), 'a registered class without a test', result)
check(says(found, 'TestNothing has no [Test]', severity='warning', code='LUMI4021'), 'a method named like a test', found)

project(one_class(GOOD_MEMBER + '  private\n    [Test] procedure Unseen;', {**GOOD, 'procedure Unseen': 'Check.Fail(\'x\');'}))
code, found, result = lumi()
check(says(found, 'Unseen does not run', severity='warning', code='LUMI4021'), 'a private test', result)

forgotten = ('unit OtherTests;\ninterface\nuses\n  LumiTests;\ntype\n  [Tests]\n  TOtherTests = class\n  public\n    [Test] procedure Other;\n'
             '  end;\nimplementation\nprocedure TOtherTests.Other;\nbegin\n  Check.Fail(\'x\');\nend;\n'
             'initialization\n  RegisterTests([TOtherTests]);\nend.\n')
project(one_class(GOOD_MEMBER, GOOD), extra={'OtherTests.pas': forgotten})
code, found, result = lumi()
check(code == 0 and says(found, 'the tests of OtherTests do not run', severity='warning', code='LUMI0099'), 'a unit the program does not use', result)
project(one_class(GOOD_MEMBER, GOOD), uses='LumiTests, OtherTests', extra={'OtherTests.pas': forgotten})
code, found, result = lumi()
check(code == 3 and not says(found, 'do not run', severity='warning'), 'used by another unit: it runs', result)

# --- nothing looked at, memory left ---
project(one_class(GOOD_MEMBER + '    [Test] procedure Empty;\n    [Test] procedure Leaks;\n    [Test] procedure Swallows;\n'
                  '    [Test] procedure EmptyPart;',
                  {**GOOD, 'procedure Empty': '', 'procedure Leaks': 'TObject.Create;\n  Check.IsTrue(True);',
                   'procedure Swallows': 'try\n    Check.Equal(1, 2);\n  except\n  end;',
                   'procedure EmptyPart': "Check.IsTrue(True);\n  Test.Run('hollow', procedure begin end);"}))
code, found, result = lumi()
check(says(found, 'TSomeTests.Empty checked nothing', severity='warning', code='LUMI0097'), 'a test without a check', result)
check(says(found, 'hollow checked nothing', severity='warning', code='LUMI0097'), 'a part without a check', found)
check(says(found, 'TSomeTests.Leaks leaves 1 block', severity='warning', code='LUMI0098'), 'a test that leaves memory', found)
check(code == 3 and says(found, 'TSomeTests.Swallows', 'something caught the exception'), 'a failed check whose exception was swallowed', found)

# --- not written yet ---
project(one_class(GOOD_MEMBER + '    [Test] procedure Number;\n    [Test] procedure Text;\n    [Test] procedure Kind;\n    [Test] procedure Close;\n'
                  '    [Test] procedure Nothing;\n    [Test] procedure Part;\n'
                  "    [TestData(1, 2, 3)]\n    [TestData(2, 3, 'ToDo')]\n    [TestData('3, 4, ToDo')]\n"
                  '    procedure Sum(AOne, ATwo, AExpected: Integer);',
                  {**GOOD, 'procedure Number': 'Check.Equal(ToDo, 42); // number', 'procedure Text': "Check.Equal(ToDo, 'a' + #10);",
                   'procedure Kind': 'Check.Equal<TStringSplitOptions>(ToDo, TStringSplitOptions.ExcludeEmpty);',
                   'procedure Close': 'Check.Near(ToDo, 1.5, 0.1);', 'procedure Nothing': 'Test.NotWritten;',
                   'procedure Part': "Test.Run('part', procedure begin Check.Equal(ToDo, True); end);",
                   'procedure Sum(AOne, ATwo, AExpected: Integer)': 'Check.Equal(AExpected, AOne + ATwo);'}))
code, found, result = lumi()
events = {}
program = next(WORK.rglob('Some.exe'), None)
if program:
    for line in subprocess.run([str(program)], capture_output=True, timeout=60).stdout.decode('utf-8', errors='replace').splitlines():
        if line.startswith('{"event":"test"'):
            event = json.loads(line)
            events[event['method']] = event
open_ones = {name: event.get('notWritten', {}) for name, event in events.items() if event['status'] == 'ignored'}
check(code == 0 and sorted(open_ones) == ['Close', 'Kind', 'Nothing', 'Number', 'Part', 'Sum[2]', 'Sum[3]', 'Text'] and
      events['Sum[1]']['status'] == 'pass', 'ToDo: neither passed nor failed', (result, events))
check(open_ones.get('Number') == {'actual': '42', 'line': line_with('// number'), 'unit': 'SomeTests'} and
      open_ones['Text'].get('actual') == 'a\n' and open_ones['Text'].get('text') and open_ones['Kind'].get('actual') == 'ExcludeEmpty' and
      open_ones['Close'].get('actual') == '1.5' and open_ones['Part'].get('actual') == 'True' and 'actual' not in open_ones['Nothing'] and
      open_ones['Sum[2]'].get('actual') == '5' and open_ones['Sum[3]'].get('actual') == '7', 'and the value it got is told', open_ones)

# --- rows of data ---
rows = ['TestData(1, 2)', 'TestData(1)', "TestData(1, 'a')", "TestDataFrom('Nowhere')", "TestDataFile('nowhere.txt')", 'TestData(1, 300)',
        "TestData('1, \"2')"]
project(one_class('\n'.join(f'    [{row}]' for row in rows) + '\n    procedure Row(AOne: Integer; ATwo: Byte);\n'
                  '    [Test] procedure NoRow(AOne: Integer);',
                  {'procedure Row(AOne: Integer; ATwo: Byte)': 'Check.IsTrue(AOne < ATwo);',
                   'procedure NoRow(AOne: Integer)': 'Check.IsTrue(True);'}))
code, found, result = lumi()
check(code == 3 and not says(found, 'Row[1]'), 'the row that fits runs', result)
for number, words in [(2, 'the row has 1 values, the method 2 parameters'), (3, 'is not a whole number'), (4, 'no public class function Nowhere'),
                      (5, 'no file nowhere.txt'), (6, '300 does not fit Byte'), (7, 'a double quote is not closed')]:
    check(says(found, f'TSomeTests.Row[{number}]', words), f'a row that does not fit: {rows[number - 1]}', found)
check(says(found, 'TSomeTests.NoRow', 'no row of data'), 'parameters and no row', found)
check(set(lines_of(found, 'TSomeTests.Row[')) == {('SomeTests.pas', line_with('procedure TSomeTests.Row('))}, "their line: the method's", found)

# --- the class's preparation ---
project(one_class('    [SetupAll] class procedure Before;\n' + GOOD_MEMBER + '    [Test] procedure Also;',
                  {**GOOD, 'class procedure Before': "raise Exception.Create('no database');", 'procedure Also': 'Check.IsTrue(True);'}))
code, found, result = lumi()
check(code == 3 and says(found, 'TSomeTests.Good', 'no database') and says(found, 'TSomeTests.Also', 'no database'),
      '[SetupAll] fails: so does each test of the class', result)
project(one_class('    constructor Create(AValue: Integer);\n' + GOOD_MEMBER, {**GOOD, 'constructor Create(AValue: Integer)': ''}))
code, found, result = lumi()
check(code == 3 and says(found, 'TSomeTests.Good', 'Create has parameters'), 'a class that cannot be made', result)

# --- the names asked for ---
project(one_class(GOOD_MEMBER + '    [TestData(1)]\n    [TestData(2)]\n    procedure Row(AOne: Integer);\n    [Test] procedure Bad;',
                  {**GOOD, 'procedure Row(AOne: Integer)': 'Check.Equal(1, AOne);', 'procedure Bad': "Check.Fail('bad');"}))
code, found, result = lumi('--only=TSomeTests.Good')
check(code == 0 and not says(found, 'TSomeTests'), '--only: one test', result)
code, found, result = lumi('--only=TSomeTests.Row[1]')
check(code == 0, '--only: one row', result)
code, found, result = lumi('--only=TSomeTests.Row')
check(code == 3 and says(found, 'Row[2]') and not says(found, 'Bad'), '--only: a test with its rows', result)
code, found, result = lumi('--only=TSomeTests.Gone')
check(code == 3 and says(found, 'no test is named TSomeTests.Gone'), '--only: a name that is none', result)
code, found, result = lumi('--only=TSomeTests.Good,TSomeTests.Gone')
check(code == 3 and says(found, 'no test is named TSomeTests.Gone'), '--only: one of two names is none', result)
run = subprocess.run([str(LUMI), 'tests', str(WORK), '--hiden'], capture_output=True, timeout=60)
check(run.returncode == 2 and b'--hiden' in run.stdout, 'a misspelt option', run.stdout)

# --- the program's end ---
project(one_class(GOOD_MEMBER, GOOD) + '\nfinalization\n  Halt(7);')
code, found, result = lumi()
check(code == 3 and says(found, 'exit code 7'), 'the program fails after its last test', result)
project(one_class(GOOD_MEMBER, {'procedure Good': "Write('no line end'); Check.Fail('told');"}))
code, found, result = lumi()
check(code == 3 and says(found, 'told'), 'a test that writes without ending its line', result)

# --- edited again right after a run: what is there now runs (times in steps of two seconds took the old unit) ---
wrong = []
project(one_class(GOOD_MEMBER, {'procedure Good': '{$I Value.inc}'}), extra={'Value.inc': 'Check.Equal(1, 1);'})
for turn in range(8):
    value = 1 + turn % 2
    if turn < 4:
        (WORK / 'Value.inc').write_text(f'Check.Equal(1, {value});', 'utf-8')
    else:
        source = one_class(GOOD_MEMBER, {'procedure Good': f'Check.Equal(1, {value});'})
        (WORK / 'SomeTests.pas').write_text(f'unit SomeTests;\ninterface\nuses\n  LumiTests;\n{source}\nend.\n', 'utf-8')
    code, found, result = lumi()
    if code != (0 if value == 1 else 3):
        wrong.append((turn, value, code))
check(not wrong, 'a unit edited right after a run is compiled again', wrong)

# --- an exception out of a window's message ---
project(one_class('    procedure Tick(ASender: TObject);\n    [Test] procedure Modal;\n' + GOOD_MEMBER,
                  {**GOOD, 'procedure Tick(ASender: TObject)': "raise Exception.Create('from a timer'); // tick",
                   'procedure Modal': 'var Form := autofree TForm.CreateNew(nil);\n  var Timer := TTimer.Create(Form);\n  Timer.Interval := 20;\n'
                                      '  Timer.OnTimer := Tick;\n  Timer.Enabled := True;\n  Form.ShowModal;\n  Check.IsTrue(True);'}),
        uses='LumiTests, System.SysUtils, System.Classes, Vcl.Forms, Vcl.Timers', settings={'testTimeout': 20})
code, found, result = lumi('--hidden')
check(code == 3 and says(found, 'TSomeTests.Modal raised: Exception: from a timer') and
      lines_of(found, 'TSomeTests.Modal') == [('SomeTests.pas', line_with('// tick'))] and not says(found, 'TSomeTests.Good'),
      "a message handler's exception: the test's error, the modal form gone, the next test runs", result)

shutil.rmtree(WORK, ignore_errors=True)
print('UNIT TESTS OK' if not failures else f'UNIT TESTS FAILED: {failures}')
sys.exit(1 if failures else 0)
