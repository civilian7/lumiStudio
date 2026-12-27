"""check MathAccuracy's output against exact (fractions) or high-precision (decimal) references.

    python check.py accuracy.txt [--crt]

Per function: the cases, how many are not correctly rounded, the worst error in ulps of the result and, where the
problem itself cancels (sums, finance), the worst error in units of the rounding of its terms (eps * sum of |terms|,
which is what any double implementation is bound by). Special results (Inf, 0, NaN) must match exactly. Exit code 1
when a limit below is passed. --crt also prints the same table for the Windows CRT on the same inputs."""

import math
import struct
import sys
from collections import defaultdict
from decimal import Decimal, localcontext
from fractions import Fraction
from functools import lru_cache

EPS = Fraction(1, 2 ** 53)
IRR_GRID = [-0.999999, -0.99999, -0.9999, -0.999, -0.99, -0.9, -0.5, -0.2, -0.05, 0, 0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10, 100, 1e3, 1e6]


def f(h):
    return struct.unpack('<d', struct.pack('<Q', int(h, 16)))[0]


# ---- references ----

def compute_pi(digits):
    with localcontext() as ctx:
        ctx.prec = digits + 10

        def arctan_inv(n):
            x = Decimal(1) / n
            x2 = x * x
            total = term = x
            k = 1
            limit = Decimal(10) ** (-(digits + 5))
            while True:
                term *= -x2
                delta = term / (2 * k + 1)
                if abs(delta) < limit:
                    break
                total += delta
                k += 1
            return total

        return +(16 * arctan_inv(5) - 4 * arctan_inv(239))


PI = compute_pi(420)
LN2 = None


@lru_cache(maxsize=None)
def sincos(x):
    """sin and cos of the double x to ~70 significant digits"""
    d = Decimal(x)
    with localcontext() as ctx:
        ctx.prec = 80 + max(0, d.adjusted())
        twopi = 2 * PI
        r = d - (d / twopi).to_integral_value() * twopi
    with localcontext() as ctx:
        ctx.prec = 75
        r = +r
        r2 = r * r
        s = term = r
        k = 1
        while abs(term) > Decimal(10) ** -90 * (abs(s) + Decimal(10) ** -300):
            term = -term * r2 / ((2 * k) * (2 * k + 1))
            s += term
            k += 1
        c = term = Decimal(1)
        k = 1
        while abs(term) > Decimal(10) ** -90:
            term = -term * r2 / ((2 * k - 1) * (2 * k))
            c += term
            k += 1
        return s, c


def hyperbolic(name, d):
    """the hyperbolic functions and their inverses, LnXP1 and ExpM1; None outside their domain"""
    if name in ('asech', 'acsch', 'acoth'):
        if d == 0:
            return None
        name, d = {'asech': 'acosh', 'acsch': 'asinh', 'acoth': 'atanh'}[name], 1 / d
    if name == 'acosh':
        return (d + (d * d - 1).sqrt()).ln() if d >= 1 else None
    if name == 'atanh' and abs(d) >= 1 or name == 'lnxp1' and d <= -1:
        return None
    if abs(d) < Decimal('1E-25'):  # the first two terms; the next is 50 digits smaller
        cube = d * d * d
        small = {'sinh': d + cube / 6, 'tanh': d - cube / 3, 'asinh': d - cube / 6, 'atanh': d + cube / 3,
                 'lnxp1': d - d * d / 2, 'expm1': d + d * d / 2, 'cosh': 1 + d * d / 2, 'sech': 1 - d * d / 2}
        if name in small:
            return small[name]
        return 1 / small['sinh' if name == 'csch' else 'tanh'] if d != 0 else None
    if name == 'asinh':
        return ((abs(d) + (d * d + 1).sqrt()).ln()).copy_sign(d)
    if name == 'atanh':
        return ((1 + d) / (1 - d)).ln() / 2
    if name == 'lnxp1':
        return (1 + d).ln()
    up = min(max(d, Decimal(-1600)), Decimal(1600)).exp()  # past both ends of a double
    if name == 'expm1':
        return up - 1
    down = 1 / up
    return {'sinh': lambda: (up - down) / 2, 'cosh': lambda: (up + down) / 2, 'tanh': lambda: (up - down) / (up + down),
            'coth': lambda: (up + down) / (up - down), 'csch': lambda: 2 / (up - down),
            'sech': lambda: 2 / (up + down)}[name]()


HYPERBOLIC = ('sinh', 'cosh', 'tanh', 'coth', 'csch', 'sech', 'asinh', 'acosh', 'atanh', 'acoth', 'acsch', 'asech',
              'lnxp1', 'expm1')


def reference(name, xs):
    global LN2
    with localcontext() as ctx:
        ctx.prec = 70
        if LN2 is None:
            LN2 = Decimal(2).ln()
        if name in ('sin', 'cos', 'tan', 'cot'):
            s, c = sincos(xs[0])
            return {'sin': s, 'cos': c, 'tan': s / c, 'cot': c / s if s != 0 else None}[name]
        d = [Decimal(x) for x in xs]
        if name == 'exp':
            return d[0].exp()
        if name in HYPERBOLIC:
            ctx.prec = 110  # what cancels between 1E-25 and 1
            return hyperbolic(name, d[0])
        if name == 'log10':
            return d[0].log10() if d[0] > 0 else None
        if name == 'log2':
            return d[0].ln() / LN2 if d[0] > 0 else None
        if name == 'hypot':
            return (d[0] * d[0] + d[1] * d[1]).sqrt()
        if name == 'pow':
            if d[0] <= 0:
                return None
            return (d[1] * d[0].ln()).exp()
        if name == 'intpow':
            n = int(xs[1])
            if d[0] == 0:
                return None
            ctx.prec = 90
            return d[0] ** n
    raise ValueError(name)


def to_double(exact):
    """the correctly rounded double of a Decimal or Fraction (inf past the range)"""
    try:
        if isinstance(exact, Fraction):
            return float(exact)
        return float(exact)
    except OverflowError:
        return math.inf if exact > 0 else -math.inf


def to_single(exact):
    try:
        return struct.unpack('<f', struct.pack('<f', to_double(exact)))[0]
    except OverflowError:
        return math.inf if exact > 0 else -math.inf


def ulp_single(value):
    return 2.0 ** max(math.frexp(value)[1] - 24, -149)


def ulp_error(got, exact, single=False):
    cr = to_single(exact) if single else to_double(exact)
    if math.isinf(cr) or cr == 0:
        return cr, (0.0 if got == cr else math.inf)
    if math.isnan(got) or math.isinf(got):
        return cr, math.inf
    return cr, float(abs(Fraction(got) - Fraction(exact)) / Fraction(ulp_single(cr) if single else math.ulp(cr)))


class Stats:
    def __init__(self):
        self.cases = 0
        self.not_cr = 0
        self.worst = 0.0
        self.worst_at = None
        self.scaled = 0.0
        self.scaled_at = None

    def add(self, got, exact, at, scale=None, single=False):
        cr, err = ulp_error(got, exact, single)
        self.cases += 1
        if got != cr:
            self.not_cr += 1
        if err > self.worst:
            self.worst, self.worst_at = err, at
        if scale is not None and scale != 0 and not math.isinf(err):
            scaled = float(abs(Fraction(got) - Fraction(exact)) / (EPS * scale))
            if scaled > self.scaled:
                self.scaled, self.scaled_at = scaled, at


ours = defaultdict(Stats)
crt = defaultdict(Stats)


def table(stats, title):
    print(title)
    for name in sorted(stats):
        s = stats[name]
        scaled = f'  terms {s.scaled:8.2f} eps' if s.scaled_at is not None else ''
        print(f'  {name:10} {s.cases:7} cases  not correctly rounded {s.not_cr:6} ({100.0 * s.not_cr / max(s.cases, 1):5.2f}%)'
              f'  worst {s.worst:10.3f} ulp{scaled}  at {s.worst_at}')


# ---- statistics ----

def dsqrt(fraction):
    with localcontext() as ctx:
        ctx.prec = 60
        return (Decimal(fraction.numerator) / Decimal(fraction.denominator)).sqrt()


def check_stats(data, results):
    n = len(data)
    xs = [Fraction(x) for x in data]
    total = sum(xs)
    squares = sum(x * x for x in xs)
    absolute = sum(abs(x) for x in xs)
    mean = total / n
    at = f'n={n} first={data[0]!r}'
    names = ['sum', 'sumofsquares', 'mean', 'variance', 'stddev', 'popnvariance', 'popnstddev', 'meanandstddev.mean',
             'meanandstddev.stddev', 'norm']
    got = dict(zip(names, results))
    ours['sum'].add(got['sum'], total, at, absolute)
    ours['sumofsquares'].add(got['sumofsquares'], squares, at, squares)
    ours['mean'].add(got['mean'], mean, at, absolute / n)
    ours['meanandstddev.mean'].add(got['meanandstddev.mean'], mean, at, absolute / n)
    ours['norm'].add(got['norm'], dsqrt(squares), at)
    if n >= 2:
        deviations = sum((x - mean) ** 2 for x in xs)
        # what rounding the data and the mean costs a two-pass variance: eps * (sum (x-mean)^2 + n * mean^2 * ...)
        scale = deviations + n * (absolute / n) ** 2 * 0  # the deviations themselves
        ours['variance'].add(got['variance'], deviations / (n - 1), at, deviations / (n - 1))
        ours['popnvariance'].add(got['popnvariance'], deviations / n, at, deviations / n)
        ours['stddev'].add(got['stddev'], dsqrt(deviations / (n - 1)), at)
        ours['popnstddev'].add(got['popnstddev'], dsqrt(deviations / n), at)
        ours['meanandstddev.stddev'].add(got['meanandstddev.stddev'], dsqrt(deviations / (n - 1)), at)


# ---- finance ----

def finance(name, values, got):
    rate, periods, present, future, payment, time, period = values
    n, t, p = int(periods), int(time), int(period)
    r, pv, fv, pmt = Fraction(rate), Fraction(present), Fraction(future), Fraction(payment)
    q = 1 + r

    def parts(n):
        qn = q ** n
        factor = (qn - 1) / r * (q if t == 1 else 1)
        return qn, factor

    qn, factor = parts(n)
    at = f'r={rate!r} n={n} pv={present} fv={future} pmt={payment} t={t} p={p}'
    full_payment = -(fv + pv * qn) / factor
    if name == 'fv':
        exact, scale = -(pv * qn + pmt * factor), abs(pv * qn) + abs(pmt * factor)
    elif name == 'pv':
        exact, scale = -(fv + pmt * factor) / qn, (abs(fv) + abs(pmt * factor)) / qn
    elif name == 'pmt':
        # the numerator FV + PV*q^n = (PV+FV) + PV*(q^n-1): the smaller terms of the two forms (each cancels where
        # the other does not)
        terms = min(abs(fv) + abs(pv * qn), abs(pv + fv) + abs(pv * (qn - 1)))
        exact, scale = full_payment, terms / abs(factor)
    else:
        # the scale is what the problem itself is sensitive to (balance = (PV*(q^n-q^k) + FV*(1-q^k))/(q^n-1));
        # not the terms of PV*q^k + PMT*(q^k-1)/r, which cancel - measuring against those hid a wrong result
        c = q if t == 1 else 1
        k = p - 1
        if t == 1 and p == 1:
            interest, interest_scale = Fraction(0), Fraction(0)
        else:
            balance = (pv * (qn - q ** k) + fv * (1 - q ** k)) / (qn - 1)
            interest = -balance * r / c
            interest_scale = (abs(pv * (qn - q ** k)) + abs(fv * (1 - q ** k))) / abs(qn - 1) * abs(r) / c
        if name == 'ipmt':
            exact, scale = interest, interest_scale
        else:
            exact = full_payment - interest
            if t == 1 and p == 1:
                scale = (abs(fv) + abs(pv * qn)) / abs(factor)
            else:
                scale = abs(r) * (abs(pv) + abs(fv)) * q ** (k - (1 if t == 1 else 0)) / abs(qn - 1)
    ours[name].add(got, exact, at, scale)


def depreciation(name, values, got):
    cost, salvage, life, period = [Fraction(v) for v in values]
    life, period = int(life), int(period)
    at = f'cost={values[0]} salvage={values[1]} life={life} period={period}'
    if name == 'sln':
        exact = (cost - salvage) / life
    elif name == 'syd':
        exact = (cost - salvage) * (life - period + 1) * 2 / (life * (life + 1))
    else:
        rate = min(Fraction(2, life), Fraction(1))
        book = cost
        exact = Fraction(0)
        for _ in range(period):
            dep = book * rate
            if book - dep < salvage:
                dep = book - salvage
            if dep < 0:
                dep = Fraction(0)
            book -= dep
            exact = dep
    ours[name].add(got, exact, at, cost)


def npv_exact(rate, flows, start):
    q = 1 + Fraction(rate)
    total = Fraction(0)
    discount = Fraction(1) if start else 1 / q
    for flow in flows:
        total += Fraction(flow) * discount
        discount /= q
    return total


def irr_exact(flows, rate):
    """the root next to rate: one exact Newton step from it (quadratic, so the step is the distance to the root to
    far below a double's precision when rate is right, and large when it is not); None when rate <= -1"""
    q = 1 + Fraction(rate)
    if q <= 0:
        return None
    value = Fraction(0)
    derivative = Fraction(0)
    discount = Fraction(1)
    for i, flow in enumerate(flows):
        value += Fraction(flow) * discount
        derivative -= i * Fraction(flow) * discount / q
        discount /= q
    if derivative == 0:
        return None
    return Fraction(rate) - value / derivative


# ---- main ----

limits = {  # worst ulps allowed for ours
    # sin/cos: System's (toolchain, Cephes - docs\compiler-backlog.md), tan/cot above 2^20*pi/2 are their quotient;
    # measured with --long: 1.53 and 2.77
    # exp: System's (toolchain); 0.51, 0.75 where the result is subnormal
    'exp': 0.8, 'expm1': 2.0,
    # hyperbolic: measured with --long: 1.98 at most, the inverses 2.74 (acosh), 2.45 (acsch), 2.12 (asech)
    'sinh': 2.0, 'cosh': 2.0, 'tanh': 2.0, 'coth': 2.0, 'csch': 2.0, 'sech': 2.0, 'asinh': 2.0, 'acosh': 3.0,
    'atanh': 2.0, 'acoth': 2.0, 'acsch': 2.8, 'asech': 2.5, 'lnxp1': 2.0,
    'sin': 2.0, 'cos': 2.0, 'tan': 3.5, 'cot': 3.5, 'log10': 1.0, 'log2': 1.0, 'hypot': 1.2, 'pow': 1.0,
    'intpow': 1.0, 'irr': 1.0, 'npv': 1.0, 'npv.start': 1.0, 'norm': 1.5, 'stddev': 2.0, 'popnstddev': 2.0,
    'meanandstddev.stddev': 2.0, 'sln': 0.5, 'syd': 0.5,
}
# where the problem itself cancels: the worst error in eps times the sizes it is sensitive to
scaled_limits = {'sum': 4, 'mean': 4, 'sumofsquares': 4, 'variance': 4, 'popnvariance': 4, 'fv': 8, 'pv': 8,
                 'pmt': 8, 'ipmt': 8, 'ppmt': 8, 'ddb': 2}

path = '?'
data = flows = None
special_failures = []
lines = open(sys.argv[1]).read().splitlines()
for line in lines:
    parts = line.split()
    if not parts:
        continue
    name = parts[0]
    if name == '#':
        path = parts[-1]
        continue
    if name == 'data':
        data = [f(h) for h in parts[1:]]
        continue
    if name == 'stats':
        check_stats(data, [f(h) for h in parts[1:]])
        continue
    if name == 'flows':
        flows = [f(h) for h in parts[1:]]
        continue
    if name == 'npv':
        rate = f(parts[1])
        at = f'rate={rate!r} flows={len(flows)}'
        scale_end = npv_exact(rate, [abs(x) for x in flows], False)
        scale_start = npv_exact(rate, [abs(x) for x in flows], True)
        ours['npv'].add(f(parts[2]), npv_exact(rate, flows, False), at, scale_end)
        ours['npv.start'].add(f(parts[3]), npv_exact(rate, flows, True), at, scale_start)
        continue
    if name == 'irr':
        if parts[1] == 'none':
            # InternalRateOfReturn's promise: a sign change between rates of its grid where the value is finite
            values = [npv_exact(rate, flows, True) for rate in IRR_GRID]
            finite = [v for v in values if abs(v) < 1e300]
            if any(a * b <= 0 for a, b in zip(finite, finite[1:])):
                special_failures.append(f'irr found no rate but one exists: flows={flows[:4]}...')
            continue
        got = f(parts[1])
        exact = irr_exact(flows, got)
        if exact is None:
            special_failures.append(f'irr returned {got!r} (no root there) for flows={flows[:4]}...')
        else:
            # the value has rounding errors of eps * sum |c| q^-i, which move the root by that over the slope
            q = 1 + Fraction(got)
            size = sum(abs(Fraction(c)) / q ** i for i, c in enumerate(flows))
            slope = sum(-i * Fraction(c) / q ** (i + 1) for i, c in enumerate(flows))
            ours['irr'].add(got, exact, f'flows={len(flows)} first={flows[0]}', size / abs(slope))
        continue
    if name in ('fv', 'pv', 'pmt', 'ipmt', 'ppmt'):
        finance(name, [f(h) for h in parts[1:-1]], f(parts[-1]))
        continue
    if name in ('sln', 'syd', 'ddb'):
        depreciation(name, [f(h) for h in parts[1:-1]], f(parts[-1]))
        continue

    target = crt if name.startswith('crt.') else ours
    base = name.split('.')[-1]  # crt.sin, single.sinh
    args = [f(h) for h in parts[1:-1]]
    got = f(parts[-1])
    if any(math.isnan(a) or math.isinf(a) for a in args):
        continue
    exact = reference(base, args)
    if exact is None:
        continue
    single = name.startswith('single.')
    target[name if single else base].add(got, exact, parts[1:-1], single=single)

table(ours, f'System.Math ({path} path)')
if '--crt' in sys.argv:
    table(crt, 'Windows CRT (ucrtbase), same inputs')

failed = []
for name, s in ours.items():
    if name.startswith('single.') and s.worst > 1.0:
        failed.append(f'{name} {s.worst:.3f} ulp of a Single > 1.0')
    if name in limits and s.worst > limits[name]:
        failed.append(f'{name} {s.worst:.3f} ulp > {limits[name]}')
    if name in scaled_limits and s.scaled > scaled_limits[name]:
        failed.append(f'{name} {s.scaled:.1f} eps of the terms > {scaled_limits[name]}')
    if s.worst == math.inf:
        failed.append(f'{name}: a special result (Inf, 0, NaN) is wrong at {s.worst_at}')
failed += special_failures
for item in failed:
    print('FAIL', item)
if failed:
    sys.exit(1)
print('ACCURACY OK')
