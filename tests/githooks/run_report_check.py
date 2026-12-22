"""The commit check (tools/githooks/check_core_tests.py) accepts only a whole self-test run with nothing failing."""
import importlib.util
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location('check_core_tests', ROOT / 'tools' / 'githooks' / 'check_core_tests.py')
hook = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hook)

CHECKS = '\ufeffok   command router: 239 routed [0 ms]\nok   form text: form Form1 {\n}\n [5 ms]\n'
CASES = [
    ('a whole run', CHECKS + 'done full: 2 checks, 0 failed, 141 s\n', ''),
    ('a check that failed', CHECKS + 'FAIL save: x [1 ms]\ndone full: 3 checks, 1 failed, 141 s\n', 'failed'),
    ('a run that broke off', CHECKS, 'broke off'),
    ('a run of some checks', CHECKS + 'done only windowMenu: 2 checks, 0 failed, 9 s\n', 'only a part'),
    ('an end that counts a failure', CHECKS + 'done full: 2 checks, 1 failed, 141 s\n', 'failed'),
    ('text after the end', CHECKS + 'done full: 2 checks, 0 failed, 141 s\nok   more: [0 ms]\n', 'broke off'),
    ('no checks', 'done full: 0 checks, 0 failed, 0 s\n', 'failed'),
    ('an empty report', '', 'empty'),
]

wrong = 0
for name, report, expected in CASES:
    problem = hook.self_test_problem(report)
    if (expected not in problem) if expected else problem:
        wrong += 1
        print(f'{name}: expected "{expected}", got "{problem}"')
print('REPORT CHECK OK' if wrong == 0 else f'{wrong} wrong')
sys.exit(1 if wrong else 0)
