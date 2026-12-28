"""Texts to numbers and back: every way there is, against the correctly rounded value. Prints FLOAT TEXT OK.

    python -I tests/rtl/floattext/run_floattext.py [--count N] [--seed N] [--measure] [--no-build]

The reference is Python's float(text) and repr(float), which round correctly (a half to the even one); for Single and
for the digits it is exact arithmetic (fractions, decimal). The texts: 1 to 17 digits with small exponents, any exponent,
halves between two Doubles and what lies just beside them, subnormal numbers, the ends of the range, 20 to 800 digits,
and the same for Single, where reading a Double first and rounding again goes wrong.

Showing: fewer than 15 digits or places are repr(value) rounded by decimal's ROUND_HALF_UP, from 15 on they are the digits of
what is stored; every way to show a number must agree with that, and so must a table of texts written by hand.

--measure: the share of wrong answers for each way and kind of text, nothing fails. Outputs go to out/tests/rtl/floattext."""

import argparse
from collections import defaultdict
from decimal import Decimal, getcontext, localcontext, ROUND_HALF_EVEN, ROUND_HALF_UP
from fractions import Fraction
import math
from pathlib import Path
import random
import struct
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
# every digit of a Double
getcontext().prec = 1200
ROOT = Path(__file__).resolve().parents[3]
WORK = ROOT / 'out' / 'tests' / 'rtl' / 'floattext-data'
EXE_NAME = 'FloatText.exe'
# System's Val belongs to the toolchain: told, not judged (and so are the digits of its Str)
TOOLCHAIN_WAYS = {'Val', 'SingleVal'}


def double_of(bits):
    return struct.unpack('<d', struct.pack('<Q', bits))[0]


def bits_of(value):
    return struct.unpack('<Q', struct.pack('<d', value))[0]


def single_of(bits):
    return struct.unpack('<f', struct.pack('<I', bits))[0]


def nearest_single(text):
    """the bits of the Single nearest to the exact value of the text, a half to the even one"""
    negative = text.lstrip().startswith('-')
    sign = 0x80000000 if negative else 0
    near = abs(float(text))
    if near > 3.5e38:
        return sign | 0x7F800000
    try:
        found = struct.unpack('<I', struct.pack('<f', near))[0]
    except OverflowError:
        found = 0x7F800000
    exact = None
    for low in (found - 1, found):
        if low < 0 or low >= 0x7F800000:
            continue
        high = low + 1
        high_value = Fraction(2) ** 128 if high == 0x7F800000 else Fraction(single_of(high))
        middle = (Fraction(single_of(low)) + high_value) / 2
        if Fraction(near) == middle if not math.isinf(near) else False:
            exact = abs(Fraction(text.strip())) if exact is None else exact
            if exact == middle:
                found = low if low % 2 == 0 else high
            else:
                found = low if exact < middle else high
            break
    return sign | found


def exact_text(value):
    """a Fraction whose denominator is a power of two, all its digits"""
    power = 0
    denominator = value.denominator
    while denominator > 1:
        denominator >>= 1
        power += 1
    return str(value.numerator * 5 ** power), -power


def write(digits, exponent, rng):
    """the same number in one of the ways to write it"""
    if exponent <= 0 and -exponent <= len(digits) + 20 and rng.random() < 0.7:
        digits = digits.rjust(-exponent + 1, '0')
        return digits if exponent == 0 else digits[:exponent] + '.' + digits[exponent:]
    if rng.random() < 0.5 and len(digits) > 1:
        return f'{digits[0]}.{digits[1:]}E{exponent + len(digits) - 1}'
    return f'{digits}E{exponent}'


def texts(count, rng):
    def digits(length):
        return str(rng.randint(10 ** (length - 1), 10 ** length - 1))

    for index in range(count):
        length = 1 + index % 4
        yield '1-4 digits', write(digits(length), -rng.randint(0, 4), rng)
        yield '5-15 digits', write(digits(5 + index % 11), -rng.randint(0, 15), rng)
        yield '16-17 digits', write(digits(16 + index % 2), -rng.randint(0, 17), rng)
        yield '17 digits, any exponent', write(digits(17), rng.randint(-324, 292), rng)
        yield '1-19 digits, any exponent', write(digits(1 + index % 19), rng.randint(-342, 308), rng)
        yield 'shortest of any Double', repr(double_of(rng.getrandbits(63) % 0x7FF0000000000000)).replace('e+', 'E')
    for index in range(count // 2):
        near = double_of(rng.randint(bits_of(1e-5), bits_of(1e17))) if index % 2 else \
            double_of(rng.randint(1, 0x7FEFFFFFFFFFFFFE))
        middle = (Fraction(near) + Fraction(double_of(bits_of(near) + 1))) / 2
        whole, exponent = exact_text(middle)
        yield 'a half, exactly', write(whole, exponent, rng)
        yield 'just above a half', write(whole + '0' * rng.randint(0, 30) + '1', None, rng) if exponent is None else \
            beside(whole, exponent, rng, 1)
        yield 'just below a half', beside(whole, exponent, rng, -1)
        cut = 17 + index % 8
        if len(whole) > cut:
            kept = str(int(whole[:cut]) + index // 2 % 2)
            yield 'a half, 17-25 digits of it', write(kept, exponent + len(whole) - cut, rng)
    for index in range(count // 2):
        bits = rng.randint(1, 0x000FFFFFFFFFFFFF) >> rng.randint(0, 51)
        value = double_of(max(bits, 1))
        yield 'subnormal', repr(value).replace('e', 'E')
        yield 'subnormal', write(digits(17), rng.randint(-341, -324), rng)
        yield '20-800 digits', write(digits(rng.randint(20, 800)), -rng.randint(0, 800), rng)
        yield '20-40 digits', write(digits(rng.randint(20, 40)), rng.randint(-60, 40), rng)
    for index in range(count // 2):
        low = rng.randint(1, 0x7F7FFFFE) if index % 2 else rng.randint(0x3A000000, 0x4D000000)
        middle = (Fraction(single_of(low)) + Fraction(single_of(low + 1))) / 2
        whole, exponent = exact_text(middle)
        yield 'a half of Singles', write(whole, exponent, rng)
        yield 'beside a half of Singles', beside(whole, exponent, rng, 1 if index % 4 < 2 else -1)
    for text in EDGES:
        yield 'edges', text


def beside(whole, exponent, rng, way):
    zeros = rng.randint(0, 40)
    whole = str(int(whole) * 10 ** (zeros + 1) + way)
    return write(whole, exponent - zeros - 1, rng)


EDGES = ['0', '-0', '0.0', '-0.0', '0E999', '1', '-1', '9007199254740993', '9007199254740992', '-9007199254740993',
         '9007199254740993.00000000000000000000000000001', '1.7976931348623157E308', '1.7976931348623158E308',
         '2.2250738585072014E-308', '2.2250738585072011E-308', '2.2250738585072012E-308', '4.9406564584124654E-324',
         '2.4703282292062328E-324', '2.4703282292062327E-324', '5E-324', '3E-324', '2E-324', '1E-400', '-1E-400',
         '1' + '0' * 308, '0.' + '0' * 323 + '5', '3.4028235E38', '1.4E-45', '7.1E-46', '1.17549435E-38',
         '6.631236846766476E-316', '7.3177701707893310E15', '1E23', '8.5E22', '89255E-22', '104110013277974872254E-225']

# what is no number, and how else a number may be written: as they are answered since the platform's first version
GRAMMAR = {'': False, ' ': False, '.': True, '.5': True, '5.': True, '+5': True, '- 5': False, '1e5': True, '1E+5': True,
           '1E': False, '1E+': True, 'E5': True, '1.2.3': False, '0x10': False, '$10': False, '1_0': False, 'Inf': True,
           '-Inf': True, '+Inf': True, 'Nan': True, 'NAN': True, 'infinity': False, '1,5': False, '１': False,
           '  7  ': True, '7 7': False, '--7': False, '1d5': False}


def run(exe, *arguments):
    result = subprocess.run([str(exe), *map(str, arguments)], capture_output=True, timeout=1800)
    if result.returncode:
        sys.exit(f'{arguments[0]}: exit code {result.returncode} ' + (result.stdout + result.stderr).decode('utf-8', 'replace')[-800:])
    return result.stdout.decode('utf-8', 'replace')


def answers(path):
    for line in path.read_text('utf-8-sig').splitlines():
        yield dict(part.split('=', 1) for part in line.split())


def form_text(value):
    """a number of a form's binary as text: 17 digits, three of the exponent"""
    sign, digits, exponent = round_digits(value, 17, ROUND_HALF_UP).as_tuple()
    exponent += len(digits) - 1
    digits = ''.join(map(str, digits)).ljust(17, '0')
    return f"{'-' * sign}{digits[0]}.{digits[1:]}E{'-' if exponent < 0 else '+'}{abs(exponent):03}"


def json_text(value):
    """the shortest digits; without an exponent from 1E-4 to 1E15 (more than 15 digits: 1E-5 to 1E17); .0 after a whole number"""
    sign, digits, exponent = Decimal(repr(value)).normalize().as_tuple()
    digits = ''.join(map(str, digits))
    first = exponent + len(digits) - 1
    lowest, highest = (-4, 14) if len(digits) <= 15 else (-5, 16)
    if lowest <= first < 0:
        text = '0.' + digits.rjust(-exponent, '0')
    elif 0 <= first <= highest:
        digits = digits.ljust(first + 1, '0')
        text = digits[:first + 1] + '.' + (digits[first + 1:] or '0')
    else:
        text = digits[0] + ('.' + digits[1:] if len(digits) > 1 else '') + f'E{first}'
    return '-' * sign + text


def round_digits(value, count, rounding=ROUND_HALF_EVEN):
    """value (a Double) rounded to count digits, a half of its exact value to the even digit or as asked"""
    with localcontext() as context:
        context.prec = count
        context.rounding = rounding
        context.Emin, context.Emax = -999999, 999999
        return context.create_decimal(Decimal(value))


def shortest(value, is_single):
    """the decimal that is seen: repr, for a Single its shortest text"""
    if not is_single:
        return Decimal(repr(value))
    for count in range(1, 10):
        for text in (f'{value:.{count - 1}e}',):
            if single_of(nearest_single(text)) == value:
                return Decimal(text)


def seen_places(value, places, is_single):
    """value with so many places after the point"""
    if places < 15 or value == 0:
        return shortest(value, is_single).quantize(Decimal(1).scaleb(-places), ROUND_HALF_UP)
    exact = Decimal(value)
    # 17 digits at most
    last = max(-places, exact.adjusted() - 16)
    return exact.quantize(Decimal(1).scaleb(last), ROUND_HALF_UP).quantize(Decimal(1).scaleb(-places))


def seen_digits(value, count, is_single):
    """value with so many significant digits"""
    if value == 0:
        return Decimal(0)
    return round_digits(shortest(value, is_single) if count < 15 else Decimal(value), count, ROUND_HALF_UP)


def exponent_text(value, count, is_single, exponent_digits=3):
    sign, digits, exponent = seen_digits(value, count, is_single).as_tuple()
    exponent = exponent + len(digits) - 1 if value else 0
    digits = ''.join(map(str, digits)).ljust(count, '0')[:count]
    return f"{'-' * sign}{digits[0]}.{digits[1:]}E{'-' if exponent < 0 else '+'}{abs(exponent):0{exponent_digits}}"


def fixed_text(value, places, is_single, grouped=False):
    seen = seen_places(value, places, is_single)
    text = f'{abs(seen):{"," if grouped else ""}.{places}f}'
    if len(text.replace(',', '').split('.')[0]) + places + 2 > 255:
        return exponent_text(value, 2, is_single, 3)
    return ('-' if seen < 0 else '') + text


def general_text(value, count, is_single):
    sign, digits, exponent = seen_digits(value, count, is_single).normalize().as_tuple()
    digits = ''.join(map(str, digits))
    first = exponent + len(digits) - 1
    if value == 0:
        return '0'
    if -4 <= first < 0:
        text = '0.' + digits.rjust(-exponent, '0')
    elif 0 <= first < count:
        digits = digits.ljust(first + 1, '0')
        text = digits[:first + 1] + ('.' + digits[first + 1:] if digits[first + 1:] else '')
    else:
        text = digits[0] + ('.' + digits[1:] if len(digits) > 1 else '') + f'E{first}'
    return '-' * sign + text


def shown(way, value):
    """what the way must show"""
    is_single = way.startswith('Single.')
    way = way.removeprefix('Single.')
    if is_single:
        value = struct.unpack('<f', struct.pack('<f', value))[0]
    if way in ('FloatToStr', 'FieldPlain'):
        return general_text(value, 15, is_single)
    if way in ('Helper2', 'Point'):
        return fixed_text(value, 2, is_single)
    if way == 'FieldMoney':
        return fixed_text(value, 2, is_single, True)
    if way.startswith(('Mask', 'Field')):
        mask = way.removeprefix('Mask').removeprefix('Field')
        if mask == '0.00E+00':
            return exponent_text(value, 3, is_single, 2)
        places = len(mask.partition('.')[2])
        # the masks stop where a whole number has more than 18 digits
        if abs(seen_places(value, places, is_single)) >= Decimal(10) ** 17:
            # a field gives the mask the Double that is written as its Single
            return general_text(float(shortest(value, is_single)), 15, False)
        text = fixed_text(value, places, is_single, ',' in mask)
        return text.rstrip('0').rstrip('.') if mask.endswith('#') else text
    name = way.removeprefix('Format.').rstrip('0123456789')
    count = int(way[len(way.rstrip('0123456789')):])
    if name in ('Fixed', 'f'):
        return fixed_text(value, count, is_single)
    if name in ('Number', 'n', 'Money', 'm'):
        return fixed_text(value, count, is_single, True)
    if name in ('General', 'g'):
        return general_text(value, count, is_single)
    return exponent_text(value, count, is_single)


# written by hand: the number, the way, the text
SHOWN = [(1.005, 'Fixed2', '1.01'), (-1.005, 'Fixed2', '-1.01'), (2.675, 'Mask0.00', '2.68'), (1.005, 'Mask#,##0.00', '1.01'),
         (-1.005, 'Mask0.00', '-1.01'), (1.005, 'Field#,##0.00', '1.01'), (1.005, 'Single.Field#,##0.00', '1.01'),
         (9.995, 'Mask0.00', '10.00'), (999.995, 'Mask#,##0.00', '1,000.00'), (999999.995, 'Number2', '1,000,000.00'),
         (-9.995, 'Single.Fixed2', '-10.00'), (0.5, 'Fixed0', '1'), (1.5, 'Mask0', '2'), (2.5, 'Mask0', '3'), (-2.5, 'Fixed0', '-3'),
         (0.49999999999999994, 'Fixed0', '0'), (0.285, 'Format.f2', '0.29'), (50.894999999999996, 'Fixed2', '50.89'),
         (50.894999999999996, 'Mask0.00', '50.89'), (20709731.499999996, 'Fixed0', '20709731'), (1.005, 'General3', '1.01'),
         (9.995, 'Exponent3', '1.00E+001'), (1.115, 'Mask0.00E+00', '1.12E+00'), (0.1, 'Fixed14', '0.10000000000000'),
         (0.1, 'General17', '0.10000000000000001'), (1.005, 'Fixed18', '1.004999999999999900'), (-0.0, 'Fixed2', '0.00'),
         (-0.0, 'Money0', '0'), (-0.001, 'Money0', '0'), (-0.001, 'Money2', '0.00'), (-0.001, 'Mask0.00', '0.00'),
         (5e-324, 'General3', '5E-324'), (5e-324, 'Mask0.00', '0.00'), (1.7976931348623157e308, 'Exponent7', '1.797693E+308'),
         (1e22, 'Fixed2', '10000000000000000000000.00'), (0.1, 'Single.FloatToStr', '0.100000001490116'),
         (0.1, 'Single.General9', '0.1'), (16777216.0, 'Single.Fixed0', '16777216'), (1.005, 'Single.Point', '1.01'),
         (float('nan'), 'Number2', 'Nan'), (float('inf'), 'Number2', '+Inf'), (float('-inf'), 'Money2', '-Inf'),
         (float('inf'), 'Mask0.00E+00', '+Inf'), (float('-inf'), 'Mask0.00', '-Inf'), (float('nan'), 'Mask0.00', 'NaN')]


def shown_values(count, rng):
    yield from (1.005, 2.675, -1.005, 9.995, 99.995, 0.0, -0.0, -0.004, 0.005, -0.005, 5e-324, 1e-15, 1e15, 1e16, 1e17, 1e18, 1e23, 1e-6,
                0.1 + 0.2, 123456789012345.67, 12345678901234.565, 1.7e251, 9.6e252, 1.7976931348623157e308)
    for index in range(count):
        size = 10 ** (4 + index % 9)
        sign = -1 if rng.random() < 0.3 else 1
        yield sign * (rng.randint(0, size) * 10 + 5) / 1000
        yield sign * (rng.randint(0, size) + 0.5)
        yield sign * (rng.randint(0, size) * 10 + 5) / 100
        yield sign * rng.randint(0, size) / 100
        yield sign * float('9' * rng.randint(1, 9) + '.' + '9' * rng.randint(0, 4) + '5')
        yield rng.randint(1, size) / 100 * rng.choice((1.1, 0.1, 0.033, 0.07, 0.035, 1.05))
        yield rng.randint(1, size) / rng.choice((3, 7, 12, 365))
        # the Double beside one that ends in 5
        yield double_of(bits_of((rng.randint(1, size) * 10 + 5) / 1000) + rng.choice((-1, 1)))
        yield float(f'{rng.randint(1, 99999)}5e{rng.randint(-30, 30)}')
        yield rng.random() * 10.0 ** rng.randint(-20, 20)
        yield double_of(rng.getrandbits(63) % 0x7FF0000000000000 | rng.getrandbits(1) << 63)
        yield single_of(rng.randint(0x30000000, 0x50000000))


def holds(way, text):
    """whether what the way reads into has room for all of the number: it cuts what is more before a Double is asked for"""
    if way == 'Form':
        # without a point or an exponent it is a whole number of a form's text, an Int64
        return not text.lstrip('-').isdigit() or abs(int(text)) < 1 << 63
    if way not in ('TDecimal', 'Bcd'):
        return True
    digits, exponent = Decimal(text).as_tuple()[1:]
    if way == 'TDecimal':
        return len(digits) <= 200
    return -63 <= exponent and max(len(digits), -exponent) + max(exponent, 0) <= 64


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--count', type=int, default=6000)
    parser.add_argument('--seed', type=int, default=20261228)
    parser.add_argument('--measure', action='store_true')
    parser.add_argument('--no-build', action='store_true')
    options = parser.parse_args()
    rng = random.Random(options.seed)
    WORK.mkdir(parents=True, exist_ok=True)
    folder = ROOT / 'tests' / 'rtl' / 'floattext'
    if not options.no_build:
        built = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'build', str(folder)], capture_output=True)
        if built.returncode:
            sys.exit((built.stdout + built.stderr).decode('utf-8', 'replace')[-3000:])
    exe = next(path for path in (ROOT / 'out' / 'tests' / 'rtl' / 'floattext' / EXE_NAME, folder / 'out' / EXE_NAME) if path.exists())
    failures = 0
    table = subprocess.run([sys.executable, '-I', str(ROOT / 'tools' / 'rtl' / 'gen_float_powers.py'), '--check'], capture_output=True)
    if table.returncode:
        print('[FAIL] the powers of five: ' + table.stderr.decode('utf-8', 'replace').strip())
        failures += 1

    # ---- reading ----
    cases = [(kind, text if rng.random() < 0.8 or text.startswith('-') else '-' + text) for kind, text in texts(options.count, rng)]
    (WORK / 'texts.txt').write_text('\n'.join(text for _, text in cases), 'utf-8')
    run(exe, 'read', WORK / 'texts.txt', WORK / 'read.txt')
    asked, wrong, refused, first = defaultdict(int), defaultdict(int), defaultdict(int), {}
    worst = defaultdict(int)
    for (kind, text), ways in zip(cases, answers(WORK / 'read.txt'), strict=True):
        expected = bits_of(float(text))
        single = nearest_single(text)
        for way, got in ways.items():
            is_single = way.startswith('Single')
            right = single if is_single else expected
            if not holds(way, text):
                continue
            asked[way, kind] += 1
            if got == '-':
                # out of the range: a way may refuse the number, or give an infinity
                if right & (0x7FFFFFFF if is_single else 0x7FFFFFFFFFFFFFFF) == (0x7F800000 if is_single else 0x7FF0000000000000):
                    continue
                refused[way, kind] += 1
                first.setdefault((way, kind), f'{text[:60]} refused')
                continue
            got = int(got, 16)
            # JSON and decimals know no negative zero
            if got != right and not (got << 1 & 0xFFFFFFFFFFFFFFFF == 0 and right in (0x80000000, 1 << 63)):
                wrong[way, kind] += 1
                worst[way, kind] = max(worst[way, kind], abs(got - right))
                first.setdefault((way, kind), f'{text[:60]} ({len(text)}): {got:X} for {right:X}')
    kinds = list(dict.fromkeys(kind for kind, _ in cases))
    ways = list(dict.fromkeys(way for way, _ in asked))
    for way in ways:
        for kind in kinds:
            bad = wrong[way, kind] + refused[way, kind]
            if bad:
                print(f'{"[told]" if options.measure or way in TOOLCHAIN_WAYS else "[FAIL]"} {way}, {kind}: {wrong[way, kind]} wrong '
                      f'(by {worst[way, kind]} at most), {refused[way, kind]} refused of {asked[way, kind]} '
                      f'({100 * bad / asked[way, kind]:.3f}%)  {first[way, kind]}')
                if way not in TOOLCHAIN_WAYS:
                    failures += 1
        if not any(wrong[way, kind] + refused[way, kind] for kind in kinds):
            print(f'[OK]   {way}: {sum(asked[way, kind] for kind in kinds)} texts')

    # ---- what is a number ----
    (WORK / 'grammar.txt').write_text('\n'.join(GRAMMAR), 'utf-8')
    run(exe, 'read', WORK / 'grammar.txt', WORK / 'grammar-out.txt')
    for (text, is_number), found in zip(GRAMMAR.items(), answers(WORK / 'grammar-out.txt')):
        if options.measure:
            print(f'       {text!r}: ' + ' '.join(f'{way}={found.get(way)}' for way in ('TryStrToFloat', 'TextToFloat', 'Val', 'SingleTryStrToFloat')))
        for way in ('TryStrToFloat', 'SingleTryStrToFloat'):
            if (found[way] != '-') != is_number:
                print(f'[FAIL] {way}({text!r}): {found[way]}')
                failures += 1

    # ---- writing ----
    values = [bits_of(value) for value in (0.1, 0.3, 1 / 3, 1e23, 5e-324, 1.7976931348623157e308, 2.2250738585072014e-308, 123456789.125, 0.5, 100.0)]
    for _ in range(options.count):
        values += [rng.getrandbits(63) % 0x7FF0000000000000 | rng.getrandbits(1) << 63, bits_of(rng.random()),
                   bits_of(rng.randint(1, 10 ** 9) / 100), bits_of(rng.randint(1, 10 ** 15) / 10 ** rng.randint(0, 15)),
                   rng.randint(1, 0x000FFFFFFFFFFFFF), bits_of(round(rng.random() * 100, 2) * 1.1)]
    (WORK / 'bits.txt').write_text('\n'.join(f'{value:016X}' for value in values), 'utf-8')
    run(exe, 'write', WORK / 'bits.txt', WORK / 'write.txt')
    asked, wrong, first = defaultdict(int), defaultdict(int), {}

    def judge(way, right, said):
        asked[way] += 1
        if not right:
            wrong[way] += 1
            first.setdefault(way, said)

    for raw, found in zip(values, answers(WORK / 'write.txt'), strict=True):
        value = double_of(raw)
        for way in ('General17', 'Exponent17', 'Shortest', 'Xlsx', 'Json'):
            judge(f'{way} read by Python', float(found[way]) == value, f'{found[way]} for {value!r}')
        judge('Shortest is the shortest', len(Decimal(found['Shortest']).normalize().as_tuple().digits) ==
              len(Decimal(repr(value)).normalize().as_tuple().digits) and Decimal(found['Shortest']) == Decimal(repr(value)),
              f"{found['Shortest']} for {value!r}")
        for way, count in (('Exponent17', 17), ('Exponent16', 16), ('Exponent15', 15), ('FloatToStr', 15), ('General17', 17)):
            right = round_digits(value, count, ROUND_HALF_UP)
            judge(f'{way}: the digits', Decimal(found[way]) == right, f'{found[way]} for {right}')
        for count in (1, 2, 7, 9, 14, 15, 16, 17) if value else ():
            got, right = Decimal(found[f'Rounded{count}']), round_digits(abs(value), count, ROUND_HALF_UP)
            judge(f'Rounded{count}', got == right and len(got.as_tuple().digits) == count, f"{found[f'Rounded{count}']} for {right}")
        # a number without a point goes into the form's binary as a whole number
        judge('Form text', found['Form'] == form_text(value) or found['Form'] == found['Shortest'].lstrip('+') and value == int(value), f"{found['Form']} for {form_text(value)}")
        judge('Json: the text', found['Json'] == json_text(value), f"{found['Json']} for {json_text(value)}")
        for way in ('Back17', 'BackShortest', 'BackJson'):
            judge(f'{way} (written and read here)', found.get(way) == f'{raw:016X}', f'{found.get(way)} for {raw:016X}')
        if 'SingleShortest' in found:
            low = raw & 0xFFFFFFFF
            judge('SingleShortest read by Python', nearest_single(found['SingleShortest']) == low or low << 1 & 0xFFFFFFFF == 0,
                  f"{found['SingleShortest']} for {low:08X}")
            right = seen_digits(single_of(low), 9, True)
            judge('SingleExponent9: the digits', Decimal(found['SingleExponent9']) == right, f"{found['SingleExponent9']} for {right}")
            judge('BackSingle (written and read here)', found.get('BackSingle') == f'{low:08X}' or low << 1 & 0xFFFFFFFF == 0,
                  f"{found.get('BackSingle')} for {low:08X}")

    # ---- showing ----
    values = [value for value, _, _ in SHOWN] + list(shown_values(options.count // 4, rng))
    (WORK / 'shown-bits.txt').write_text('\n'.join(f'{bits_of(value):016X}' for value in values), 'utf-8')
    run(exe, 'show', WORK / 'shown-bits.txt', WORK / 'shown.txt')
    for index, (value, found) in enumerate(zip(values, answers(WORK / 'shown.txt'), strict=True)):
        if index < len(SHOWN):
            _, way, right = SHOWN[index]
            judge('Shown, by hand', found.get(way) == right, f'{way} {found.get(way)} for {right} ({value!r})')
        if math.isfinite(value):
            for way, got in found.items():
                right = shown(way, value)
                judge(f'Shown, {way}', got == right, f'{got} for {right} ({value!r})')

    for way in asked:
        told = options.measure
        if wrong[way] and not told:
            failures += 1
        print(f'{"[told]" if wrong[way] and told else "[FAIL]" if wrong[way] else "[OK]  "} {way}: {wrong[way]} wrong of {asked[way]} '
              f'({100 * wrong[way] / asked[way]:.3f}%) {first.get(way, "")}')

    if options.measure:
        print(run(exe, 'speed'))
    if failures and not options.measure:
        sys.exit(f'FLOAT TEXT FAILED: {failures}')
    print('FLOAT TEXT OK' if not options.measure else 'measured')


if __name__ == '__main__':
    main()
