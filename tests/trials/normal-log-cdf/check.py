"""Compare two explicit tail policies for the real Float64 log CDF."""

from __future__ import annotations

from decimal import Decimal, localcontext
import hashlib
import math
import operator
from pathlib import Path
import platform
import random
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory

import mpmath as mp
import numpy as np
import scipy
from scipy import special

from coefficients import generate

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SAMPLE_HASH = "8eff2788a6fc065abcaf4e8a79e252de55cfe4529ce46e997bb4b0ac9ff93981"


def bits(x):
    return struct.unpack(">Q", struct.pack(">d", x))[0]


def corpus():
    """Reconstruct the historical sweep by input word, including signaling NaNs."""
    words = {0x7FF8000000000000, 0xFFF8000000000000, 0x7FF8000000000123,
             0x7FF0000000000001, 0xFFF0000000000001}

    def around(center, radius):
        for sign in (0, 1 << 63):
            mid = center | sign
            words.update(range(max(0, mid - radius), mid + radius + 1))

    for x in (0., 1., 16., 8., 8.3, 37., 37.5, 37.67712072049518, 38., 38.5, 40.,
              math.sqrt(sys.float_info.max), math.sqrt(sys.float_info.max) * math.sqrt(2),
              sys.float_info.max, sys.float_info.min):
        around(bits(x), 64)
    for exponent in range(-1074, 1024):
        around(bits(math.ldexp(1., exponent)), 1)
    rng = random.Random(518018)
    words.update(rng.getrandbits(64) for _ in range(4096))
    for low, high, n in ((-16, 16, 2048), (-40, 40, 2048), (36, 39, 1024), (-1000, -16, 1024)):
        words.update(bits(rng.uniform(low, high)) for _ in range(n))
    # Saturation of the CDF, SciPy clipping, mathematical subnormal and
    # zero transitions, and the two distinct negative overflow boundaries.
    for center in (0x402095B059D67C4D, 0x4042D6ABE44AFC43, 0x4042C27B05BF1A0B,
                   0x40433E21DC3F3BD8, 0x5FF6A09E667F3BCC, 0x5FF6A09E667F3BCD):
        around(center, 128)
    raw = np.array(sorted(words), dtype=">u8")
    assert hashlib.sha256(raw.tobytes()).hexdigest() == SAMPLE_HASH
    return raw.astype(np.uint64).view(np.float64)


def neighborhoods():
    rng = np.random.default_rng(2887)
    anchors = np.unique(np.r_[0., np.arange(1, 161) / 16, np.arange(1, 513) / 64,
                              16., 32., 37.67712072049519, 38.48540833556734,
                              10 ** rng.uniform(-10, 1.5, 2000)])
    words = anchors.view(np.int64)[:, None] + np.arange(-50, 51)
    x = words.ravel().view(np.float64)
    x = x[np.isfinite(x)]
    return np.unique(np.r_[x, -x])


def mathematical(x):
    if math.isnan(x) or x == -math.inf:
        return x
    if x >= 40:
        return -0.0
    t = mp.mpf(x)
    if x >= 0:
        value = mp.log1p(-mp.erfc(t / mp.sqrt(2)) / 2)
        if abs(value) < sys.float_info.min:
            return -math.ldexp(int(mp.nint(mp.ldexp(-value, 1074))), -1074)
        return float(value)
    if x >= -16:
        return float(mp.log(mp.erfc(-t / mp.sqrt(2)) / 2))
    # Consecutive partial sums bracket the integral by integration by parts.
    base = -t*t/2 - mp.log(-t) - mp.log(2*mp.pi)/2
    term = total = mp.mpf(1)
    r = 1 / (t*t)
    for k in range(1, 100):
        term *= -(2*k - 1) * r
        old = total
        total += term
        if abs(term) < mp.mpf("1e-40"):
            answer = float(base + mp.log(total))
            assert answer == float(base + mp.log(old)), x.hex()
            return answer
    raise AssertionError(x.hex())


def references(x):
    with np.errstate(all="ignore"):
        pinned = special.log_ndtr(x)
    answers = []
    for digits in (100, 180):
        with mp.workdps(digits):
            answers.append(np.array([mathematical(float(v)) for v in x]))
    keep = ~np.isnan(x)
    assert np.array_equal(*(a[keep].view(np.uint64) for a in answers))
    return answers[0], pinned


def class_disagreements(mathematical_values, pinned):
    return ((mathematical_values == 0) != (pinned == 0)) | (
        np.isinf(mathematical_values) != np.isinf(pinned)
    )


def verify_tail(x, expected):
    """Independent Decimal bounds near the normal/subnormal and zero edges."""
    mask = (x >= 37.5) & (x < 40)
    with localcontext() as ctx:
        ctx.prec = 90
        density = Decimal(
            "0.3989422804014326779399460599343818684758586311649346576659258296706579258993018385"
        )
        scale = Decimal(2) ** 1074
        # Work in subnormal units. This margin also covers replacing
        # -log(1-p) by p here, where p < 5e-308.
        pad = Decimal("1e-45")
        for point, answer in zip(x[mask], expected[mask], strict=True):
            t = Decimal.from_float(float(point))
            base = (-t*t/2).exp() * density * scale / t
            term = total = Decimal(1)
            for k in range(1, 19):
                term *= -(2*k - 1) / (t*t)
                previous = total
                total += term
            lower = float(-((base * previous - pad) / scale))
            upper = float(-((base * total + pad) / scale))
            assert bits(lower) == bits(upper) == bits(answer), point.hex()
    print(mask.sum(), "Decimal tail checks")


def run(binary, x):
    text = "\n".join(map(str, x.view(np.int64)))
    out = subprocess.check_output([binary], input=text, text=True)
    rows = out.splitlines()
    assert len(rows) == len(x)
    words = np.array([tuple(map(int, line.split())) for line in rows], dtype=np.uint64)
    assert words.shape == (len(x), 2)
    return words.view(np.float64).T.copy()


def check_order(x, actual):
    order = np.argsort(x)
    order = order[~np.isnan(x[order])]
    check_neighbors(x, actual, order)


def check_neighbors(x, actual, order, take=operator.getitem):
    bad = np.flatnonzero(take(actual, order[:-1]) > take(actual, order[1:]))
    assert not bad.size, (len(bad), x[order[bad[0]]].hex())


def compare(x, actual, expected, *, scipy_tails):
    assert np.array_equal(np.isnan(actual), np.isnan(expected))
    assert np.all(actual.view(np.uint64)[np.isnan(x)] & (1 << 51))
    assert np.all(np.signbit(actual[~np.isnan(x)]))
    check_order(x, actual)
    ordinary = np.isfinite(expected) & (expected != 0)
    special = ~ordinary & ~np.isnan(expected)
    assert np.array_equal(actual[special].view(np.uint64), expected[special].view(np.uint64))
    got, want = actual[ordinary], expected[ordinary]
    assert np.all(np.isfinite(got) & (got < 0))
    steps = np.abs(got.view(np.int64) - want.view(np.int64))
    relative = np.abs((got - want) / want)
    good = steps <= 8
    if scipy_tails:
        good |= relative <= 3.5e-13
    assert np.all(good), (x[ordinary][~good][:5], steps[~good][:5])
    print("SciPy" if scipy_tails else "mathematical", "max steps", steps.max(),
          "max relative error", relative.max())


def build_probe(tmp, flags):
    binary = Path(tmp) / "probe"
    subprocess.run(["pixi", "run", "--locked", "mojo", "build", *flags,
                    "-I", "src", "-I", tmp, HERE / "probe.mojo", "-o", binary],
                   cwd=ROOT, check=True)
    return binary


def main():
    assert (scipy.__version__, np.__version__, mp.__version__) == ("1.18.0", "2.5.5", "1.3.0")
    print(platform.system(), platform.machine(), platform.python_version())
    subprocess.run(["pixi", "run", "--locked", "mojo", "--version"], cwd=ROOT, check=True)
    for path in (Path(__file__), HERE / "coefficients.py", HERE / "probe.mojo",
                 HERE / "adjacent.mojo", ROOT / "src/mojj/scipy_special.mojo"):
        print(path.relative_to(ROOT), hashlib.sha256(path.read_bytes()).hexdigest())
    x = corpus()
    mathematical_values, pinned = references(x)
    verify_tail(x, mathematical_values)
    disagreement = class_disagreements(mathematical_values, pinned)
    print(len(x), "input words,", disagreement.sum(), "class disagreements")
    assert np.count_nonzero((mathematical_values == 0) != (pinned == 0)) == 661
    assert np.count_nonzero(np.isinf(mathematical_values) != np.isinf(pinned)) == 1
    rng = np.random.default_rng(30291)
    holdout = np.r_[rng.uniform(-9, 9, 4096), rng.uniform(9, 39, 2048),
                    rng.uniform(-40, -9, 2048)]
    held_math, held_pinned = references(holdout)
    verify_tail(holdout, held_math)
    dense = neighborhoods()
    with TemporaryDirectory() as tmp:
        (Path(tmp) / "central.mojo").write_text(generate())
        for mode, flags in (("default", []), ("off", ["--fp-mode", "contract=off"])):
            binary = build_probe(tmp, flags)
            print(mode, hashlib.sha256(binary.read_bytes()).hexdigest())
            raw, clipped = run(binary, x)
            compare(x, raw, mathematical_values, scipy_tails=False)
            compare(x, clipped, pinned, scipy_tails=True)
            assert np.array_equal(raw != clipped, disagreement | np.isnan(x))
            print(len(holdout), "held-out inputs")
            raw, clipped = run(binary, holdout)
            compare(holdout, raw, held_math, scipy_tails=False)
            compare(holdout, clipped, held_pinned, scipy_tails=True)
            for values in run(binary, dense):
                assert np.all(np.isfinite(values) & np.signbit(values))
                check_order(dense, values)
            print(len(dense), "ordered neighborhood inputs per policy", flush=True)
            subprocess.run(["pixi", "run", "--locked", "mojo", "run", *flags,
                            "-I", "src", "-I", tmp, HERE / "adjacent.mojo"],
                           cwd=ROOT, check=True)


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("checks require Python assertions")
    with np.errstate(all="ignore"):
        main()
