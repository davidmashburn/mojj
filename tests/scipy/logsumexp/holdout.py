"""Check compiled logsumexp against SciPy and 100-decimal mpmath.

From the repository root, using the pinned oracle Python on the last line:
    pixi run mojo build -I src tests/scipy/logsumexp/differential.mojo -o /tmp/lse-default
    pixi run mojo build --fp-mode contract=off -I src tests/scipy/logsumexp/differential.mojo -o /tmp/lse-strict
    python tests/scipy/logsumexp/holdout.py /tmp/lse-default /tmp/lse-strict
"""

import math
import subprocess
import sys
from collections import Counter

import mpmath as mp
import numpy as np
import scipy
from scipy.special import logsumexp


def cases():
    rng = np.random.default_rng(191085)
    shapes = [(), (0,), (1,), (9,), (0, 3), (2, 0, 3), (0, 0), (3, 4),
              (3, 1, 4, 2), (2, 3, 5), (1, 0, 3, 2), (29, 7), (5, 3, 17)]
    extreme = np.array([-np.inf, np.inf, np.nan, np.finfo(float).max,
                        -np.finfo(float).max, -0., 0., -2.])
    for shape in shapes:
        rank = max(1, len(shape))
        for a in [rng.normal(size=shape), rng.choice(extreme, size=shape),
                  rng.uniform(-1000., 1000., size=shape)]:
            for axis in [None, *range(-rank-1, rank+1)]:
                yield np.asarray(a), axis

    for n in [2, 3, 9, 31, 127]:
        for _ in range(12):
            a = rng.normal(size=n) * rng.choice([.0625, 1., 10., 90.])
            yield a, None
            # Put the true result near zero to expose cancellation in unshifting.
            near = a - logsumexp(a)
            yield near, 0
            yield np.nextafter(near, np.inf), -1
            yield rng.choice([-10., 0., 10.], size=n), None
    for n in [1, 3, 128, 4097]:
        for gap in [37., 512., np.nextafter(512., np.inf), 700., 744., 745., 746., 747.]:
            tail = np.full(n, -gap)
            a = np.r_[0., tail]
            yield a, None
            # Both contiguous and strided lanes, with the maximum at either end.
            yield np.stack([a, a[::-1]], axis=1), 0
        yield np.r_[0., -1., np.full(n, -40.)], None
    for p in [-.5, .5]:
        for peak in [np.nextafter(p, -np.inf), p, np.nextafter(p, np.inf)]:
            for gap in [0., 1., 20., 512., 745., 1500.]:
                yield np.array([peak - gap, peak]), None
    yield np.array([-3.4424771084700354e-14, -31.]), None
    # Small output from moderate negative atoms. The observed absolute error
    # on arm64 was 2.22e-16 despite a 32-ULP difference at the output scale.
    peak = -2.0094008475303156
    yield np.array([peak, peak, peak, -2.738313355046745, -79.79636833000801,
                    -4.741800182203454, peak, -4.178828587600751, -18.848162450838206,
                    peak, -5.094413407923605, peak, -75.19113336986183,
                    -65.95932969374078, -52.35315005889006, peak]), None
    for x in [-0., -np.inf, np.inf, np.nan]:
        yield np.asarray(x), None


def reference(lane):
    """Return independent truth and a rounding scale for max + correction."""
    if np.isnan(lane).any():
        return math.nan, 0., 0.
    if not lane.size:
        return -math.inf, 0., 0.
    peak = float(max(lane))
    if math.isinf(peak):
        return peak, 0., 0.
    counts = Counter(map(float, lane))
    counts[peak] -= 1
    top = mp.mpf(peak)
    gaps = [(mp.mpf(x) - top, n) for x, n in counts.items() if n]
    weights = [(gap, n * mp.exp(gap)) for gap, n in gaps]
    tail = mp.fsum(weight for _, weight in weights)
    # An exp term's relative sensitivity to rounding x - peak is one.
    # Gaps below -800 cannot affect a Float64 for these finite fixture sizes.
    shift_error = mp.fsum(weight * abs(mp.mpf(float(gap)) - gap)
                          for gap, weight in weights if gap >= -800) / (1 + tail)
    correction = mp.log1p(tail)
    result = float(top + correction)
    # At cancellation the two summands can each be much larger than the result.
    scale = max(math.ulp(peak), math.ulp(float(correction)), math.ulp(result))
    return result, scale, float(shift_error)


def check_case(a, axis, line, summaries):
    rank = max(1, a.ndim)
    if axis is not None and not -rank <= axis < rank:
        with np.testing.assert_raises((IndexError, OverflowError)):
            logsumexp(a, axis=axis)
        assert line.startswith("error|") and "axis out of range" in line
        summaries["errors"] += 1
        return

    if axis is None:
        batch = a.reshape(1, a.size)
        dims = ()
    else:
        view = np.moveaxis(np.atleast_1d(a), axis, -1)
        dims = view.shape[:-1]
        batch = view.reshape(math.prod(dims), view.shape[-1])
    status, shape_field, bits = line.split("|")
    assert status == "ok" and tuple(map(int, shape_field.split())) == dims
    actual = np.array(bits.split(), dtype=np.uint64).view(np.float64)
    assert actual.size == len(batch)
    if not a.size and a.ndim > 1 and axis is None:
        # Pin the observed upstream divergence independently of our own result.
        # An upstream fix must prompt revisiting this check.
        with np.testing.assert_raises(IndexError):
            logsumexp(a)
        assert actual.size == 1 and actual[0] == -np.inf
        summaries["multidimensional empty full reductions"] += 1
        return
    scipy_result = np.asarray(logsumexp(a, axis=axis))
    assert scipy_result.shape == dims and scipy_result.dtype == np.float64
    for lane, raw, sc in zip(batch, actual, scipy_result.ravel(), strict=True):
        got, sc = float(raw), float(sc)
        want, scale, shift_error = reference(lane)
        if math.isnan(want):
            assert math.isnan(got) and math.isnan(sc)
        elif math.isinf(want):
            assert got == want and sc == want
        else:
            assert math.isfinite(got) and math.isfinite(sc)
            if lane.size == 1:
                assert got == want and math.copysign(1., got) == math.copysign(1., want)
            if want == 0. and scale == math.ulp(0.):
                assert got == 0. and math.copysign(1., got) == 1.
            error = abs(got - want)
            assert error <= 4 * scale, (lane, want, got, scale)
            # Strided NumPy sums round at every addition. SciPy also rounds
            # each subnormal exponential separately before accumulating.
            scipy_error = abs(sc - want)
            assert scipy_error <= (8 + lane.size) * scale + 2 * shift_error, (lane, sc, want)
            if scipy_error > 8 * scale:
                summaries["SciPy lanes above 8 scaled ULP"] += 1
            if scale <= 2 * math.ulp(want):
                summaries["max ordinary ULP"] = max(summaries["max ordinary ULP"],
                                                    error / math.ulp(want))
            else:
                summaries["max cancellation absolute error"] = max(
                    summaries["max cancellation absolute error"], error)
        summaries["atoms"] += 1
    summaries["arrays"] += 1


def main(runners):
    if (np.__version__, scipy.__version__, mp.__version__) != ("2.5.5", "1.18.0", "1.3.0"):
        raise SystemExit("Use NumPy 2.5.5, SciPy 1.18.0, and mpmath 1.3.0")
    if not runners:
        raise SystemExit("Pass at least one compiled differential runner")
    mp.mp.dps = 100
    records = list(cases())
    lines = ["|".join((" ".join(map(str, a.shape)), " ".join(map(str, a.ravel().view(np.int64))),
                       "*" if axis is None else str(axis))) for a, axis in records]
    for runner in runners:
        proc = subprocess.run([runner], input="\n".join(lines)+"\n", text=True,
                              capture_output=True, check=True)
        summaries = Counter()
        with np.errstate(all="ignore"):
            for case, line in zip(records, proc.stdout.splitlines(), strict=True):
                check_case(*case, line, summaries)
        print(f"{runner}: {len(records)} cases, {dict(summaries)}")


if __name__ == "__main__":
    main(sys.argv[1:])
