"""Makes source/rtl/sys/System.Internal.FloatText.Powers.inc: the powers of five the texts of numbers are read and written
with, in 128 bits (Lemire, Number Parsing at a Gigabyte per Second, appendix B; to 342 instead of 308 for the writing).

    python tools/rtl/gen_float_powers.py [--check]"""

from pathlib import Path
import sys

TARGET = Path(__file__).resolve().parents[2] / 'source' / 'rtl' / 'sys' / 'System.Internal.FloatText.Powers.inc'
LOWEST, HIGHEST = -342, 342


def power(exponent):
    if exponent >= 0:
        value = 5 ** exponent
        size = value.bit_length()
        return value << 128 - size if size <= 128 else value >> size - 128
    divisor = 5 ** -exponent
    size = divisor.bit_length()
    # -27 to -1: rounded up, so that a decimal that is a Double exactly is found to be one; below, cut off
    return (1 << size + 127) // divisor + (1 if exponent >= -27 else 0)


def text():
    lines = ['{ The powers of five of System.Internal.FloatText, 5^Power * 2^n with the highest of the 128 bits set: 0 to 55 exact,',
             '  -27 to -1 rounded up, the others cut off. Made by tools\\rtl\\gen_float_powers.py - do not edit }',
             'const',
             f'  LowestPower = {LOWEST};',
             f'  HighestPower = {HIGHEST};',
             '  Powers: array[LowestPower..HighestPower] of TPowerOfFive = (']
    for exponent in range(LOWEST, HIGHEST + 1):
        value = power(exponent)
        assert value >> 127 == 1
        lines.append(f'    (High: UInt64(${value >> 64:016X}); Low: UInt64(${value & (1 << 64) - 1:016X}))' +
                     (',' if exponent < HIGHEST else ');'))
    return '\r\n'.join(lines) + '\r\n'


if '--check' in sys.argv:
    if TARGET.read_bytes().replace(b'\r\n', b'\n') != text().replace('\r\n', '\n').encode('ascii'):
        sys.exit(f'{TARGET.name} is not what {Path(__file__).name} makes')
    print('FLOAT POWERS OK')
else:
    TARGET.write_bytes(text().encode('ascii'))
