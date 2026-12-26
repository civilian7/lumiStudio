"""Random expressions with the answers Python's decimal gives them, for MathExpressionTests: cases.txt.

  python -I make_cases.py

Every operation is worked out in an exact context, a division to the digits TDecimal promises: 40 significant ones, or
as many as the longer of its two numbers has, rounded half up. The seed is fixed: the same file every time.
"""
import random
from decimal import Context, Decimal, ROUND_DOWN, ROUND_HALF_UP, ROUND_UP
from pathlib import Path

COUNT = 800
EXACT = Context(prec=2000, rounding=ROUND_HALF_UP, Emin=-99999, Emax=99999)
LONGEST = 100     # a product of two such numbers still fits TDecimal's 200 digits

random.seed(20261227)


class TooLong(Exception):
    pass


def digits(value):
    return len(value.normalize(EXACT).as_tuple().digits) if value else 0


def kept(value):
    if digits(value) > LONGEST or (value and abs(value.adjusted()) > 300):
        raise TooLong
    return value


def divide(left, right):
    context = Context(prec=max(40, digits(left), digits(right)), rounding=ROUND_HALF_UP, Emin=-99999, Emax=99999)
    return context.divide(left, right)


def number():
    kind = random.randrange(6)
    if kind == 0:
        return str(random.randrange(0, 20))
    if kind == 1:
        return str(random.randrange(10 ** 18, 10 ** 19))
    if kind == 2:
        return f'{random.randrange(0, 1000)}.{random.randrange(0, 10 ** 6):06d}'
    if kind == 3:
        return f'0.{random.randrange(1, 10 ** 12):015d}'
    if kind == 4:
        return f'{random.randrange(1, 100)}E{random.randrange(-12, 13)}'
    return f'{random.randrange(0, 10 ** 6)}.{random.randrange(0, 100):02d}'


# the strength of each kind of text, as in the parser
COMPARE, ADD, MULTIPLY, SIGN, POWER, ATOM = range(6)


def wrapped(node, least):
    text, value, strength = node
    return (f'({text})', value) if strength < least else (text, value)


def make(depth):
    """(text, value, strength)"""
    if depth == 0 or random.random() < 0.12:
        text = number()
        return text, Decimal(text), ATOM

    kind = random.choice(['+', '+', '-', '-', '*', '*', '/', 'div', 'mod', '^', 'neg', '%', 'ofleft', 'round', 'unit', 'call',
                          'if', 'compare', 'bracket'])
    if kind in '+-':
        left, a = wrapped(make(depth - 1), ADD)
        node = make(depth - 1)
        right, b = wrapped(node, MULTIPLY)
        if right.endswith('%') and node[2] == ATOM or right.startswith('-'):
            right = f'({right})'      # alone after + or - a percentage is of what stands on the left
        return f'{left} {kind} {right}', EXACT.add(a, b) if kind == '+' else EXACT.subtract(a, b), ADD
    if kind == 'ofleft':
        left, a = wrapped(make(depth - 1), ADD)
        rate = f'{random.randrange(0, 200)}.{random.randrange(0, 10)}'
        part = EXACT.multiply(a, Decimal(rate) / 100)
        if random.random() < 0.5:
            return f'{left} + {rate}%', EXACT.add(a, part), ADD
        return f'{left}-{rate}%', EXACT.subtract(a, part), ADD
    if kind in ('*', '/', 'div', 'mod'):
        left, a = wrapped(make(depth - 1), MULTIPLY)
        right, b = wrapped(make(depth - 1), SIGN)
        if kind == '*':
            return f'{left} * {right}', EXACT.multiply(a, b), MULTIPLY
        if b == 0:
            raise TooLong
        if kind == '/':
            return f'{left}/{right}', divide(a, b), MULTIPLY
        if a and a.adjusted() - b.adjusted() > 150:
            raise TooLong
        if kind == 'div':
            return f'{left} div {right}', EXACT.divide_int(a, b), MULTIPLY
        return f'{left} MOD {right}', EXACT.remainder(a, b), MULTIPLY
    if kind == '^':
        base, a = wrapped(make(depth - 1), ATOM)
        power = random.randrange(-3, 7)
        if a == 0 and power <= 0:
            raise TooLong
        if digits(a) * abs(power) > 190:
            raise TooLong
        value = EXACT.power(a, abs(power))
        return f'{base}^{power}', divide(Decimal(1), value) if power < 0 else value, POWER
    if kind == 'neg':
        text, a = wrapped(make(depth - 1), POWER)
        return f'-{text}', EXACT.minus(a), SIGN
    if kind == '%':
        text, a = wrapped(make(depth - 1), ATOM)
        return f'{text}%', a / 100 if a == 0 else EXACT.multiply(a, Decimal('0.01')), ATOM
    if kind == 'round':
        text, a, _ = make(depth - 1)
        name, mode = random.choice([('ROUND', ROUND_HALF_UP), ('trunc', ROUND_DOWN), ('RoundDown', ROUND_DOWN),
                                    ('RoundUp', ROUND_UP)])
        places = random.randrange(-3, 8)
        return f'{name}({text}, {places})', a.quantize(Decimal(1).scaleb(-places), mode, EXACT), ATOM
    if kind == 'unit':
        text, a, _ = make(depth - 1)
        name = random.choice(['MRound', 'MRoundUp', 'MRoundDown', 'Ceil', 'CEILING', 'Floor'])
        unit = random.choice(['1', '10', '100', '500', '0.01', '0.05', '25', '7'])
        step = Decimal(unit)
        rest = EXACT.remainder(a, step)
        value = EXACT.subtract(a, rest)
        away = {'MRound': EXACT.abs(rest) * 2 >= step, 'MRoundUp': True, 'MRoundDown': False, 'Ceil': a > 0,
                'CEILING': a > 0, 'Floor': a < 0}[name]
        if rest and away:
            value = EXACT.add(value, step if a > 0 else -step)
        return f'{name}({text}, {unit})', value, ATOM
    if kind == 'call':
        parts = [make(depth - 1) for _ in range(random.randrange(1, 4))]
        values = [part[1] for part in parts]
        name = random.choice(['MAX', 'min', 'Sum', 'AVG', 'ABS'])
        if name == 'ABS':
            return f'ABS({parts[0][0]})', EXACT.abs(values[0]), ATOM
        total = values[0]
        for value in values[1:]:
            total = kept(EXACT.add(total, value))
        value = {'MAX': max(values), 'min': min(values), 'Sum': total, 'AVG': divide(total, Decimal(len(values)))}[name]
        return f'{name}({", ".join(part[0] for part in parts)})', value, ATOM
    if kind in ('if', 'compare'):
        left, a = wrapped(make(depth - 1), ADD)
        right, b = wrapped(make(depth - 1), ADD)
        sign, answer = random.choice([('=', a == b), ('<>', a != b), ('<', a < b), ('<=', a <= b), ('>', a > b),
                                      ('>=', a >= b)])
        if kind == 'compare':
            return f'{left} {sign} {right}', Decimal(int(answer)), COMPARE
        yes, no = make(depth - 1), make(depth - 1)
        return f'IF({left} {sign} {right}, {yes[0]}, {no[0]})', yes[1] if answer else no[1], ATOM
    text, a, _ = make(depth - 1)
    return f'({text})', a, ATOM


def checked(depth):
    """every step of the tree has to stay inside what TDecimal keeps exactly"""
    original = globals()['make']

    def guarded(level):
        text, value, strength = original(level)
        return text, kept(value), strength

    globals()['make'] = guarded
    try:
        return guarded(depth)
    finally:
        globals()['make'] = original


def main():
    lines = []
    while len(lines) < COUNT:
        try:
            text, value, _ = checked(random.randrange(2, 5))
        except TooLong:
            continue
        if len(text) > 400:
            continue
        value = value.normalize(EXACT) if value else Decimal(0)
        lines.append(f'{text}|{value:f}')
    Path(__file__).with_name('cases.txt').write_text('\n'.join(lines) + '\n', encoding='ascii', newline='\n')


main()
