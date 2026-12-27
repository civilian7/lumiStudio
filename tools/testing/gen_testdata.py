"""Writes source/testing/TestData.inc: the constructors of [TestData] (Testing.Cases).

The compiler takes constants of a known type as an attribute's arguments, not an open array: a constructor for each way
to put four kinds of values in up to four places, and for more places of one kind. A longer mixed row is a text:
[TestData('1, two, 3.5, true, 5')].

    python tools/testing/gen_testdata.py"""

import itertools
from pathlib import Path

KINDS = ['Int64', 'string', 'Double', 'Boolean']
MIXED = 4
LONGEST = 8

rows = [kinds for count in range(1, MIXED + 1) for kinds in itertools.product(KINDS, repeat=count)]
rows += [(kind,) * count for count in range(MIXED + 1, LONGEST + 1) for kind in KINDS]


def parameters(kinds):
    return '; '.join(('const ' if kind == 'string' else '') + f'A{place}: {kind}' for place, kind in enumerate(kinds, 1))


lines = ['{ Made by tools/testing/gen_testdata.py: do not edit. }', '', '{$IFDEF TEST_DATA_INTERFACE}']
lines += [f'    constructor Create({parameters(kinds)}); overload;' for kinds in rows]
lines += ['{$ELSE}']
for kinds in rows:
    values = ', '.join(f'TValue.From<{kind}>(A{place})' for place, kind in enumerate(kinds, 1))
    lines += [f'constructor TestDataAttribute.Create({parameters(kinds)});', 'begin', f'  FValues := [{values}];', 'end;', '']
lines += ['{$ENDIF}', '']
target = Path(__file__).resolve().parents[2] / 'source' / 'testing' / 'TestData.inc'
target.write_text('\n'.join(lines), 'utf-8', newline='\r\n')
print(f'{target}: {len(rows)} constructors')
