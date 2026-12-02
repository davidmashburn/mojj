"""Compare compiled Float64 softmax/log-softmax to SciPy and 120-digit arithmetic.

Build differential.mojo with -I src in default and --fp-mode contract=off modes.
Run this file with the paths to the two binaries as its arguments.
"""

from collections import Counter
from functools import lru_cache
import math
import subprocess
import sys

import mpmath as mp
import numpy as np
import scipy
from scipy.special import log_softmax, softmax


def cases():
    rng = np.random.default_rng(704391)
    huge = np.finfo(float).max
    exceptional = [-huge, huge, -np.inf, np.inf, np.nan, -0., 0., -2., 4.]
    for shape in [(), (0,), (1,), (5,), (0, 0), (0, 3), (2, 0, 3), (3, 4),
                  (1, 3, 1, 5), (2, 3, 4), (9, 11), (1,) * 63 + (3,)]:
        rank = max(1, len(shape))
        axes = [None, -rank-1, -rank, -1, 0, rank-1, rank] if rank > 5 else [None, *range(-rank-1, rank+1)]
        for a in [rng.uniform(-850, 850, size=shape), rng.normal(size=shape),
                  rng.choice(exceptional, size=shape)]:
            for axis in dict.fromkeys(axes):
                yield np.asarray(a), axis

    values = [-np.inf, np.inf, np.nan, -0., 0., 1., -huge, huge]
    for x in values:
        yield np.asarray(x), None
        for y in values:
            yield np.array([x, y]), -1
    for peak in [-huge, huge, -1e200, 1e200, -1e16, 1e16, -710., 710., -.25, .25]:
        neighbors = np.array([np.nextafter(peak, -np.inf), peak, np.nextafter(peak, np.inf)])
        for v in [np.full(5, peak), neighbors, np.r_[peak, peak, neighbors]]:
            yield v, None
            yield np.stack([v, v[::-1]], axis=1), 0
    for x, peak in [(-300.1, 400.7), (-300.1, 300.3), (-0.1, 700.)]:
        yield np.array([x, peak]), None
    for n in [1, 3, 31, 128, 1024]:
        for gap in [25., 37., 40., 511.99999999999994, 512., 512.0000000000001,
                    700., 735., 740., 744., 745., 746., 747., 750., 760., 1000.]:
            a = np.r_[np.zeros(1), np.full(n, -gap)]
            yield a, None
            yield np.stack([a, a[::-1]]), -1
            yield np.stack([a, a[::-1]], axis=1), 0
    for n in (5, 17, 67, 257):
        for scale in (1e-17, 1e-3, 1., 15., 150., 500.):
            a = rng.normal(size=(2, n)) * scale + rng.uniform(-10., 10.)
            yield a, 0
            yield a, -1
            yield a, None


    # A fresh seed covers gaps on either side of exponent boundaries and
    # adjacent representable values across the entire binary64 exponent range.
    held = np.random.default_rng(393262019)
    for center in [-745., -708., -512., -37., 0.]:
        peaks = held.uniform(-500., 500., 100)
        gaps = held.normal(center, 2.5, len(peaks))
        yield np.stack([peaks, peaks + gaps], axis=1), -1
    for _ in range(4):
        centers = np.ldexp(held.uniform(-1., 1., 70), held.integers(-1074, 1024, 70))
        yield np.stack([np.nextafter(centers, -np.inf), centers, np.nextafter(centers, np.inf)], axis=1), 1


def finite_reference(values):
    # Independent arbitrary-precision evaluation of each distinct atom, relative
    # to a common origin. Keeping the largest weight separate retains tails far
    # smaller than 10^-120 without hundreds of digits of irrelevant leading 9s.
    peak = mp.mpf(max(values))
    counts = Counter(values)
    shifted = {x: mp.mpf(x) - peak for x in counts}
    weights = {x: mp.exp(delta) for x, delta in shifted.items()}
    counts[float(peak)] -= 1
    tail = mp.fsum(count * weights[x] for x, count in counts.items())
    log_norm = mp.log1p(tail)
    return {x: (float(weights[x] / (1 + tail)), float(shifted[x] - log_norm)) for x in counts}


@lru_cache(maxsize=500)
def reference(values):
    if any(math.isnan(x) for x in values) or max(values) == -math.inf:
        return [(math.nan, math.nan)] * len(values)
    if max(values) == math.inf:
        return [(math.nan, math.nan if x == math.inf else -math.inf) for x in values]
    expected = finite_reference(values)
    return [expected[x] for x in values]


def lanes(a, axis):
    if axis is None or a.ndim == 0:
        return a.reshape(1, -1)
    moved = np.moveaxis(a, axis, -1)
    return moved.reshape(-1, moved.shape[-1])


def check(a, axis, line, stats):
    parts = line.split(";")
    assert len(parts) == 2
    try:
        sp = softmax(a, axis)
        sl = log_softmax(a, axis)
    except (ValueError, IndexError):
        assert all(part.startswith("error|") for part in parts), (a.shape, axis, line)
        stats["errors"] += 1
        return
    native = []
    for part in parts:
        status, dims, bits = part.split("|")
        assert status == "ok" and tuple(map(int, dims.split())) == a.shape
        native.append(np.array(list(map(int, bits.split())), dtype=np.uint64).view(np.float64).reshape(a.shape))
    p, l = native
    stats["arrays"] += 1
    if not a.size:
        return
    for vals, probs, logs, scipy_p, scipy_l in zip(*[lanes(v, axis) for v in (a, p, l, sp, sl)], strict=True):
        ref = reference(tuple(map(float, vals)))
        for index, (want_p, want_l) in enumerate(ref):
            for label, actual, want, pinned in [("softmax", probs[index], want_p, scipy_p[index]),
                                              ("log_softmax", logs[index], want_l, scipy_l[index])]:
                if math.isnan(want):
                    assert math.isnan(actual) and math.isnan(pinned), (label, vals, actual, pinned)
                    continue
                if not math.isfinite(want):
                    assert actual == pinned == want
                    continue
                assert math.isfinite(actual) and math.isfinite(pinned), (label, vals, actual, want, pinned)
                err = abs(float(actual) - want) / math.ulp(want)
                stats[label + " max ULP vs mpmath"] = max(stats[label + " max ULP vs mpmath"], err)
                assert err <= 4, (label, vals[:10], index, actual, want, err)
                if label == "log_softmax" and pinned == 0 and actual < 0:
                    stats["SciPy saturated peak sites"] += 1
                scale = max(math.ulp(want), math.ulp(1.) if label == "log_softmax" else 0.)
                diff = abs(float(actual) - float(pinned)) / scale
                stats[label + " max scaled ULP vs SciPy"] = max(stats[label + " max scaled ULP vs SciPy"], diff)
                assert diff <= max(512, 2 * len(vals)), (label, vals[:10], index, actual, pinned, diff)
                stats["finite atoms"] += 1
        if np.isfinite(probs).all():
            total_err = abs(math.fsum(probs) - 1.) / math.ulp(1.)
            stats["peak lane mass error (ULP)"] = max(stats["peak lane mass error (ULP)"], total_err)
            assert total_err <= 2, (a.shape, axis, total_err)


def main(runners):
    assert (np.__version__, scipy.__version__, mp.__version__) == ("2.5.5", "1.18.0", "1.3.0")
    mp.mp.dps = 120
    samples = list(cases())
    text = "".join(" ".join(map(str, a.shape)) + "|" + " ".join(map(str, a.ravel().view(np.int64))) +
                   "|" + ("*" if axis is None else str(axis)) + "\n" for a, axis in samples)
    for runner in runners:
        answer = subprocess.run([runner], input=text, text=True, capture_output=True, check=True)
        stats = Counter()
        for (a, axis), line in zip(samples, answer.stdout.splitlines(), strict=True):
            check(a, axis, line, stats)
        print(runner, len(samples), "cases", dict(sorted(stats.items())))


if __name__ == "__main__":
    with np.errstate(all="ignore"):
        main(sys.argv[1:])
