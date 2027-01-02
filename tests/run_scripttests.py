"""lumi tests: tests of a form written in JavaScript (Testing.Scripts), which the test project lists ("testScripts").

What passes is in tests/testing/scripts. Here: what fails, with the script's file and line, what would leave a script
out without a word, and that a script that changed is run without a build. Prints SCRIPT TESTS OK, exit code 0, when
every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'scripttests-work'
SOURCE = ROOT / 'tests' / 'testing' / 'scripts' / 'app'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:900]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments, command='tests', folder=WORK):
    run = subprocess.run([str(LUMI), command, str(folder), *arguments, '--json'], capture_output=True, timeout=300)
    text = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    try:
        result = json.loads(text[-1])
    except (IndexError, ValueError):
        return run.returncode, [], '\n'.join(text)
    return run.returncode, result.get('diagnostics', []), result


def settings(**more):
    (WORK / 'Some.lumiproj').write_text(json.dumps({'main': 'Some.fpr', 'paths': ['app'], **more}), 'utf-8')


def script(text, name='Order.test.js'):
    (WORK / name).write_text(text, 'utf-8')


def found_at(diagnostics, word):
    return [(Path(d['file']).name, d['line'], d['severity'], d['code']) for d in diagnostics if word in d['message']]


shutil.rmtree(WORK, ignore_errors=True)
shutil.copytree(SOURCE, WORK / 'app')
(WORK / 'Some.fpr').write_text('program Some;\n{$APPTYPE CONSOLE}\nuses\n  LumiTests;\nbegin\n  RunTests;\nend.\n', 'utf-8')
settings(testScripts=['*.test.js'])

# --- what fails, and where ---
script("""useForm('TOrderForm');
test('good', () => {
  Check.IsTrue(true);
});
test('bad', () => {
  Check.Equal('1,000', lblSum.Caption, 'the sum');
  Check.Fail('not reached');
});
function helper() {
  Check.Equal(3, 4);
}
test('in a helper', () => {
  helper();
});
test('raises', () => {
  const nothing = undefined;
  nothing.click();
});
test('the form raises', () => {
  btnAdd.click();
});
test('never', () => {
  Eventually(() => false, 200);
});
test('hollow', () => {
});
test('caught', () => {
  try { Check.Equal(1, 2); } catch (e) { }
});
test('async', async () => {
  Check.IsTrue(true);
});
test('later');
""")
code, found, result = lumi('--hidden')
if code == 1:
    sys.exit(f'the test project does not build: {found}')
error = ('Order.test.js', 6, 'error', 'LUMI0012')
check(code == 3 and found_at(found, "Order.bad failed: the sum: expected \"1,000\" but was \"0\"") == [error], 'a check that fails: its values, its line', result)
check(not found_at(found, 'not reached') and not found_at(found, 'Order.good'), 'the test ends there; the one that passes says nothing', found)
check([f[:2] for f in found_at(found, 'Order.in a helper')] == [('Order.test.js', 10)], 'a check in a function: the line of the check', found)
check([f[:2] for f in found_at(found, 'Order.raises raised: TypeError')] == [('Order.test.js', 17)], "the script's own error", found)
check([f[:2] for f in found_at(found, 'Order.the form raises raised')] == [('Order.test.js', 20)], "an exception of the form's code", found)
check([f[:2] for f in found_at(found, 'Order.never failed: not within 200 ms')] == [('Order.test.js', 23)], 'Eventually: not in time', found)
check(found_at(found, 'Order.hollow checked nothing') == [('Order.test.js', 25, 'warning', 'LUMI0097')], 'a test that checks nothing', found)
check([f[:2] for f in found_at(found, 'Order.caught')] == [('Order.test.js', 28)], 'a failed check whose exception was caught', found)
check(len(found_at(found, 'an async test is not waited for')) == 1, 'an async test', found)
check(isinstance(result, dict) and result.get('tests', {}) == {'run': 10, 'failed': 4, 'errors': 3, 'ignored': 1}, 'the counts; a test without a function is ignored',
      result)

# --- modal windows: nothing waits for somebody ---
script("""useForm('TDeskForm');
test('nobody', () => {
  btnDelete.click();
  Check.Fail('not reached');
});
test('left over', () => {
  Modal.Answer('Delete the order?', 'yes');
  Check.IsTrue(true);
});
test('no button', () => {
  Modal.Answer('Delete the order?', 'retry');
  btnDelete.click();
});
test('in the answer', () => {
  Modal.Answer('TCustomerDialog', dialog => {
    Check.Equal('Kim', dialog.edtName.Text);
  });
  btnCustomer.click();
});
test('no such part', () => {
  Modal.Answer('TCustomerDialog', dialog => {
    dialog.btnOkay.click();
  });
  btnCustomer.click();
});
test('a timer', () => {
  btnLate.click();
  Eventually(() => lblState.Caption === 'deleted');
});
test('no such answer', () => {
  Modal.Answer('x', 'perhaps');
});
test('fine after all', () => {
  Modal.Answer('', 'no');
  btnDelete.click();
  Check.Equal('kept', lblState.Caption);
});
""")
code, found, result = lumi('--hidden')
check([f[:3] for f in found_at(found, 'Order.nobody')] == [('Order.test.js', 3, 'error')] and
      len(found_at(found, 'a window nobody answers: TTaskDialog')) == 2 and len(found_at(found, 'Delete the order? (no, yes)')) >= 2,
      'a window without an answer: which, at the line that opened it', found)
check([f[:2] for f in found_at(found, 'no window came for the answer to "Delete the order?"')] == [('Order.test.js', 7)], 'an answer that is left over', found)
check([f[:2] for f in found_at(found, 'no button "retry"')] == [('Order.test.js', 12)], 'a button that is not there', found)
check([f[:2] for f in found_at(found, 'Order.in the answer')] == [('Order.test.js', 16)], 'a check in an answer: its line, told once', found)
check([f[:2] for f in found_at(found, 'btnOkay is not on the window')] == [('Order.test.js', 22)], 'a component that is not there', found)
check(len(found_at(found, 'Order.a timer')) == 1 and not found_at(found, 'not within'), 'one that a timer opened ends the waiting', found)
check([f[:2] for f in found_at(found, '"perhaps" is no button')] == [('Order.test.js', 31)], 'an answer that is no button', found)
check(isinstance(result, dict) and result.get('tests', {}).get('run') == 8 and not found_at(found, 'fine after all'), 'the next test is not hurt', result)

# --- a script that changed needs no build ---
program = WORK / 'out' / 'debug' / 'Some.exe'
built = program.stat().st_mtime_ns
script("useForm('TOrderForm');\ntest('good', () => { Check.Equal('0', lblSum.Caption); });\n")
code, found, result = lumi('--hidden')
check(code == 0 and result.get('tests', {}).get('run') == 1, 'changed: what is there now runs', result)
check(program.stat().st_mtime_ns == built, 'and nothing was built')
script("useForm('TOrderForm');\ntest('good', () => { Check.Equal('0', lblSum.Caption); });\ntest('other', () => { Check.Fail('x'); });\n"
       "test('a, b and, c', () => { Check.IsTrue(true); });\n")
code, found, result = lumi('--hidden', '--only=Order.good')
check(code == 0 and result.get('tests', {}).get('run') == 1, '--only: one test', result)
code, found, result = lumi('--hidden', '--only=Order.a, b and, c,Order.good')
check(code == 0 and result.get('tests', {}).get('run') == 2, '--only: a name with spaces and commas', result)
code, found, result = lumi('--hidden')
code, found, result = lumi('--hidden', '--failed')
check(code == 3 and result.get('tests', {}).get('run') == 1, '--failed: the one that failed', result)

# --- never left out without a word ---
script("useForm('TOrderForm');\ntest('first', () => { Check.IsTrue(true); });\ntest('second', () => {\n  let = ;\n});\n")
code, found, result = lumi('--hidden')
check(code == 3 and [f[:2] for f in found_at(found, 'SyntaxError')] == [('Order.test.js', 4)], 'a file that is no JavaScript: its line', result)
script("useForm('TOrderForm');\n")
code, found, result = lumi('--hidden')
check(code == 3 and len(found_at(found, 'the file has no test')) == 1, 'a file without a test', result)
script("test('a', () => { });\ntest('a', () => { });\n")
code, found, result = lumi('--hidden')
check(code == 3 and len(found_at(found, 'the file says no form')) == 1 and len(found_at(found, 'two tests of the file have this name')) == 1,
      'no form; a name twice', result)
script("useForm('TNowhereForm');\ntest('a', () => { });\n")
code, found, result = lumi('--hidden')
check(code == 3 and len(found_at(found, 'the program has no form TNowhereForm')) == 1, 'a form that the program does not have', result)

good = "useForm('TOrderForm');\ntest('good', () => { Check.IsTrue(true); });\n"
script(good)
settings(testScripts=['Order.test.js', 'Gone.test.js'])
code, found, result = lumi('--hidden')
check(code == 1 and [f[2:] for f in found_at(found, 'Gone.test.js')] == [('error', 'LUMI0103')], 'a script that is listed and not there', result)
code, found, result = lumi('--hidden')
check(code == 1 and len(found_at(found, 'Gone.test.js')) == 1, 'and again, the second time', result)
settings(testScripts=['Order.test.js'])
script(good, 'Other.test.js')
code, found, result = lumi('--hidden')
check(code == 0 and found_at(found, 'the tests of Other.test.js do not run') == [('Other.test.js', 1, 'warning', 'LUMI0104')], 'a script that is not listed',
      result)
(WORK / 'Other.test.js').unlink()
(WORK / 'Some.fpr').write_text('program Some;\n{$APPTYPE CONSOLE}\nbegin\nend.\n', 'utf-8')
code, found, result = lumi(command='build')
check(code == 1 and len(found_at(found, 'is for a test project')) == 1, 'an application that lists scripts', result)

# --- lumi add testscript ---
APP = WORK / 'added'
shutil.copytree(SOURCE, APP)
(APP / 'App.lumiproj').write_text('{"main": "App.fpr", "paths": ["."]}', 'utf-8')
(APP / 'App.fpr').write_text('program App;\nuses\n  Vcl.Forms, OrderUnit;\nbegin\n  Application.Run;\nend.\n', 'utf-8')
run = subprocess.run([str(LUMI), 'add', 'testscript', 'OrderForm', str(APP)], capture_output=True, timeout=60)
added = APP / 'tests' / 'OrderForm.test.js'
project = next((APP / 'tests').glob('*.lumiproj'), None) if (APP / 'tests').exists() else None
check(run.returncode == 0 and added.exists() and project and json.loads(project.read_text('utf-8-sig'))['testScripts'] == ['OrderForm.test.js'],
      'lumi add testscript: the file, the test project, its list', run.stdout.decode('utf-8', 'replace'))
code, found, result = lumi('--hidden', folder=APP / 'tests')
check(code == 0 and result.get('tests', {}) == {'run': 1, 'failed': 0, 'errors': 0, 'ignored': 1}, 'and it runs: not written yet', result)
run = subprocess.run([str(LUMI), 'add', 'testscript', 'Nowhere', str(APP)], capture_output=True, timeout=60)
check(run.returncode != 0 and b'no form Nowhere' in run.stdout + run.stderr, 'a form that is not there', run.stdout)

shutil.rmtree(WORK, ignore_errors=True)
print('SCRIPT TESTS OK' if not failures else f'SCRIPT TESTS FAILED: {failures}')
sys.exit(1 if failures else 0)
