"""Compare one or more compiled differential.mojo binaries with SciPy and 120-digit arithmetic.

Build in default and --fp-mode contract=off modes. This oracle uses NumPy 2.5.5,
SciPy 1.18.0 and mpmath 1.3.0. Invoke it with the compiled binary paths.
"""

from collections import Counter
from functools import lru_cache
import math
import random
import struct
import subprocess
import sys

import mpmath as mp
import numpy as np
import scipy
from scipy.special import entr, rel_entr, xlog1py, xlogy


def bits(x):
    return struct.unpack("q", struct.pack("d", x))[0]


def value(raw):
    return struct.unpack("d", struct.pack("Q", raw % (1 << 64)))[0]


def cases():
    rng = random.Random(0xFA9E)
    tiny = math.ulp(0.0)
    normal = sys.float_info.min
    huge = sys.float_info.max
    special = [
        0.0, -0.0, tiny, -tiny, 3*tiny, normal-tiny, normal, normal+tiny,
        -1.0, math.nextafter(-1.0, 0.0), math.nextafter(-1.0, -math.inf),
        math.nextafter(1.0, 0.0), 1.0, math.nextafter(1.0, math.inf),
        0.5, 2.0, -2.0, 1.e-200, -1.e-200, 1.e200, -1.e200,
        huge, -huge, math.inf, -math.inf, value(0x7FF0000000000012),
        value(0xFFF8000000001111),
    ]
    for x in special:
        for y in special:
            yield x, y
    for _ in range(3500):
        yield value(rng.getrandbits(64)), value(rng.getrandbits(64))
    for _ in range(1800):
        x = value(rng.randrange(1, 0x7FEFFFFFFFFFFFFF))
        step = rng.choice([-256, -31, -2, -1, 0, 1, 2, 31, 256])
        offset = rng.choice([-1, 0, 0, 1])
        y = math.ldexp(x, offset) if x < huge / 2 else x
        yield x, value(max(1, min(0x7FEFFFFFFFFFFFFF, bits(y) + step)))
    for _ in range(1500):
        x = math.ldexp(rng.uniform(0.5, 1), rng.randrange(-1013, 1000))
        yield x, x * rng.uniform(0.45, 2.25)
    for exponent in range(-1074, 1024, 3):
        x = math.ldexp(1.0, exponent)
        yield x, math.nextafter(x, 0.0)
        yield x, math.nextafter(x, math.inf)
        yield x, math.ldexp(1.0, max(-1074, min(1023, -(exponent // 2))))
    for _ in range(1000):
        x = value(rng.getrandbits(64))
        # Exercise logarithms and products close to the two real-domain boundaries.
        yield x, value(bits(rng.choice([-1.0, 1.0])) + rng.randrange(-128, 129))


@lru_cache(maxsize=None)
def log_at(x):
    return mp.log(mp.mpf(x))


@lru_cache(maxsize=None)
def log1p_at(x):
    return mp.log1p(mp.mpf(x))


def reference(x, y):
    if math.isnan(x):
        e = math.nan
    elif x == 0:
        e = 0.0
    elif x < 0 or math.isinf(x):
        e = -math.inf
    elif x == 1:
        e = -0.0
    else:
        e = float(-mp.mpf(x) * log_at(x))

    if math.isnan(x) or math.isnan(y) or x == y == math.inf:
        r = math.nan
    elif x == 0 and y >= 0:
        r = 0.0
    elif x <= 0 or y <= 0 or x == math.inf:
        r = math.inf
    elif y == math.inf:
        r = -math.inf
    else:
        r = float(mp.mpf(x) * mp.log(mp.mpf(x) / mp.mpf(y)))

    def log_product(one_plus):
        if math.isnan(x) or math.isnan(y):
            return math.nan
        if x == 0:
            return 0.0
        boundary = -1.0 if one_plus else 0.0
        if y < boundary:
            return math.nan
        if y == boundary:
            return x * -math.inf
        if y == math.inf:
            return x * math.inf
        if one_plus and y == 0:
            return x * y
        if not one_plus and y == 1:
            return x * 0.0
        return float(mp.mpf(x) * (log1p_at(y) if one_plus else log_at(y)))

    return e, r, log_product(False), log_product(True)


def distance(actual, expected):
    if math.isnan(expected):
        return 0 if math.isnan(actual) else math.inf
    if expected == 0 or not math.isfinite(expected) or not math.isfinite(actual):
        return 0 if bits(actual) == bits(expected) else math.inf
    if actual == 0 and math.copysign(1, actual) != math.copysign(1, expected):
        return math.inf
    return abs(bits(actual) - bits(expected))


def main():
    assert scipy.__version__ == "1.18.0" and np.__version__ == "2.5.5"
    mp.mp.dps = 120
    pairs = list(cases())
    x, y = (np.asarray(a) for a in zip(*pairs))
    with np.errstate(all="ignore"):
        pinned = np.column_stack((entr(x), rel_entr(x, y), xlogy(x, y), xlog1py(x, y)))
    high = [reference(a, b) for a, b in pairs]
    wire = "\n".join(f"{bits(a)} {bits(b)}" for a, b in pairs)
    for binary in sys.argv[1:]:
        rows = subprocess.run([binary], input=wire, text=True, capture_output=True, check=True).stdout.splitlines()
        stats = Counter()
        for index, (row, targets, scipy_row) in enumerate(zip(rows, high, pinned, strict=True)):
            actual = [value(int(token)) for token in row.split()]
            for name, got, exact, peer in zip(("entr", "rel_entr", "xlogy", "xlog1py"), actual, targets, scipy_row, strict=True):
                err = distance(got, exact)
                scipy_err = distance(got, peer)
                assert err <= 3, (binary, name, pairs[index], got, exact, peer, err)
                assert scipy_err <= 5, (binary, name, pairs[index], got, exact, peer, scipy_err)
                stats[name + " max ULP vs mpmath"] = max(stats[name + " max ULP vs mpmath"], err)
                stats[name + " max ULP vs SciPy"] = max(stats[name + " max ULP vs SciPy"], scipy_err)
                stats["finite outputs"] += math.isfinite(got)
        print(binary, len(pairs), "pairs", dict(sorted(stats.items())))


if __name__ == "__main__":
    main()
