r"""Operations and their results by Python's decimal, for DecimalsTests.

  python tests\system\decimals\gen_cases.py                      writes DecimalCases.inc (the same cases each time)
  python tests\system\decimals\gen_cases.py cases.txt 100000 7   writes a text of that many cases, seed 7; the test
                                                                 reads it when LUMI_DECIMAL_CASES names it
"""
import random
import sys
from decimal import (Context, Decimal, ROUND_CEILING, ROUND_DOWN, ROUND_FLOOR, ROUND_HALF_DOWN, ROUND_HALF_EVEN,
                     ROUND_HALF_UP, ROUND_UP)
from pathlib import Path

EXACT = Context(prec=2500, Emax=99999, Emin=-99999)
# in the order of TDecimalRounding
MODES = [ROUND_HALF_UP, ROUND_HALF_DOWN, ROUND_HALF_EVEN, ROUND_UP, ROUND_DOWN, ROUND_CEILING, ROUND_FLOOR]


def digits(value):
    return len(value.normalize(EXACT).as_tuple().digits)


def rounded(value, count):
    return Context(prec=count, rounding=ROUND_HALF_UP, Emax=99999, Emin=-99999).plus(value)


def text(value):
    value = value.normalize(EXACT)
    return '0' if value == 0 else format(value, 'f')


def number(rng):
    kind = rng.randrange(10)
    if kind == 0:
        return Decimal(rng.choice(['0', '1', '-1', '10', '0.1', '0.5', '9223372036854775807', '-9223372036854775808',
                                   '922337203685477.5807', '99999999999999999999', '0.0001']))
    count = rng.choice([1, 2, 3, 5, 9, 15, 19, 20, 38, 64, 120]) if kind < 9 else 200
    body = ''.join(rng.choice('0123456789' if rng.random() < 0.8 else '09') for _ in range(count))
    return Decimal(('-' if rng.random() < 0.4 else '') + body).scaleb(-rng.randrange(0, count + 5), EXACT)


def case(rng):
    op = rng.choice(['+', '-', '*', '/', '/', 'div', 'mod', 'pow', 'round', 'round', 'cmp'])
    a, b = number(rng), number(rng)
    if op == '+':
        result = rounded(EXACT.add(a, b), 200)
    elif op == '-':
        result = rounded(EXACT.subtract(a, b), 200)
    elif op == '*':
        result = rounded(EXACT.multiply(a, b), 200)
    elif op == '/':
        if b == 0:
            return None
        count = max(40, digits(a), digits(b))
        result = Context(prec=count, rounding=ROUND_HALF_UP, Emax=99999, Emin=-99999).divide(a, b)
    elif op in ('div', 'mod'):
        if b == 0:
            return None
        whole = EXACT.divide_int(a, b)
        if len(whole.as_tuple().digits) > 200:
            return None
        result = whole if op == 'div' else rounded(EXACT.remainder(a, b), 200)
    elif op == 'pow':
        b = Decimal(rng.randrange(0, 12))
        result = Decimal(1) if b == 0 else EXACT.power(a, int(b))
        if digits(result) > 200:
            return None
    elif op == 'round':
        places, mode = rng.randrange(-4, 9), rng.randrange(7)
        result = a.quantize(Decimal(1).scaleb(-places), rounding=MODES[mode], context=EXACT)
        op, b = 'round%d' % mode, Decimal(places)
    else:
        result = Decimal((a > b) - (a < b))
    return '%s|%s|%s|%s' % (op, text(a), text(b), text(result))


def cases(count, seed):
    rng = random.Random(seed)
    found = []
    while len(found) < count:
        line = case(rng)
        if line:
            found.append(line)
    return found


if len(sys.argv) > 1:
    Path(sys.argv[1]).write_text('\n'.join(cases(int(sys.argv[2]), int(sys.argv[3]))) + '\n', encoding='ascii')
else:
    lines = [line for line in cases(2000, 1) if len(line) < 230][:500]
    body = ',\n'.join("    '%s'" % line for line in lines)
    out = Path(__file__).with_name('DecimalCases.inc')
    out.write_bytes(('{ written by gen_cases.py: operation|left|right|result }\n'
                     '  DecimalCases: array[0..%d] of string = (\n%s);\n'
                     % (len(lines) - 1, body)).replace('\n', '\r\n').encode('ascii'))
