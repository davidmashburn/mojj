"""Check compiled kernels against SciPy 1.18 and 100-decimal-digit mpmath."""

import math
import subprocess
import tempfile
from pathlib import Path

import mpmath as mp
import numpy as np
import scipy
from scipy import special

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
NAMES = ("log_expit", "erf", "erfc", "ndtr")
# scipy.special.erfc checks the rounded exponent against log(DBL_MAX).
MAX_ERFC_ARGUMENT = math.sqrt(math.log(np.finfo(float).max))


def inputs():
    rng = np.random.default_rng(488321)
    transition_points = [
        0., .5, 1., math.sqrt(2), 8., 8.3, MAX_ERFC_ARGUMENT,
        MAX_ERFC_ARGUMENT / math.sqrt(.5), 37., 38., 709., 710., 745., 746.,
        -math.log(np.finfo(float).tiny), 1075 * math.log(2.),
    ]
    edge = [0., -0., math.inf, -math.inf, math.nan]
    for t in transition_points:
        for sign in (-1, 1):
            x = t * sign
            edge.extend((math.nextafter(x, -math.inf), x, math.nextafter(x, math.inf)))
    return np.concatenate((
        edge, rng.uniform(-1.5, 1.5, 2048), rng.uniform(-39., 39., 8192),
        rng.uniform(700., 746., 2048), rng.uniform(-37.7, -37.4, 2048),
        rng.bit_generator.random_raw(4096).view(np.float64),
    ))


def high_precision(x):
    if math.isnan(x):
        return (x,) * 4
    # Outside this range the finite corrections vanish on rounding to binary64.
    if x > 1024.:
        return -0., 1., 0., 1.
    if x < -1024.:
        return x, -1., 2., 0.
    t = mp.mpf(x)
    return (
        -float(mp.log1p(mp.exp(-t))),
        math.copysign(float(mp.erf(abs(t))), x),
        float(mp.erfc(t)),
        float(mp.erfc(-t / mp.sqrt(2)) / 2),
    )


def compare(name, x, actual, expected, independent):
    # SciPy deliberately clips representable true values beyond these cutoffs.
    # Check zero by bits against SciPy and independently bound the omitted tail.
    if independent and name in ("erfc", "ndtr"):
        if name == "erfc":
            clipped = x > MAX_ERFC_ARGUMENT
            ceiling = 1.18e-310
        else:
            clipped = -x * math.sqrt(.5) > MAX_ERFC_ARGUMENT
            ceiling = 5.9e-311
        assert np.all(actual[clipped].view(np.uint64) == 0)
        assert np.all(expected[clipped] <= ceiling)
        expected = expected.copy()
        expected[clipped] = 0.
    ordinary = np.isfinite(expected) & (expected != 0)
    non_nan_special = ~ordinary & ~np.isnan(expected)
    assert np.array_equal(np.isnan(actual), np.isnan(expected)), name
    assert np.array_equal(actual[non_nan_special].view(np.uint64),
                          expected[non_nan_special].view(np.uint64)), name
    observed, target = actual[ordinary], expected[ordinary]
    assert np.all(np.isfinite(observed) & (observed != 0)), name
    assert np.array_equal(np.signbit(observed), np.signbit(target)), name
    a, b = observed.view(np.uint64), target.view(np.uint64)
    distances = np.maximum(a, b) - np.minimum(a, b)
    rel = np.abs((observed - target) / target)
    max_ulp, max_rel = int(distances.max()), float(rel.max())
    if independent or name in ("log_expit", "erf"):
        limit = 2 if name == "log_expit" else 8
        assert max_ulp <= limit, (name, x[ordinary][distances.argmax()], max_ulp)
    else:
        # A few subnormal steps can exceed a relative bound.
        assert np.all((rel <= 3.5e-13) | (distances <= 8)), (name, max_ulp, max_rel)
    return max_ulp, max_rel


def main():
    assert (scipy.__version__, np.__version__, mp.__version__) == ("1.18.0", "2.5.5", "1.3.0")
    mp.mp.dps = 100
    x = inputs()
    with np.errstate(all="ignore"):
        scipy_reference = [getattr(special, name)(x) for name in NAMES]
        independent = np.array([high_precision(float(value)) for value in x]).T
        for mode, flags in (("default", []), ("contract=off", ["--fp-mode", "contract=off"])):
            with tempfile.TemporaryDirectory() as temp:
                binary = Path(temp) / "special"
                subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                                str(HERE / "differential.mojo"), "-o", str(binary)],
                               cwd=ROOT, check=True)
                run = subprocess.run([binary], input="\n".join(map(str, x.view(np.int64))),
                                     text=True, capture_output=True, check=True)
            rows = np.array([line.split() for line in run.stdout.splitlines()], dtype=np.uint64)
            assert rows.shape == (len(x), len(NAMES))
            print(mode, len(x), "inputs; worst ULP and relative error")
            for name, actual, pinned, truth in zip(NAMES, rows.T, scipy_reference, independent, strict=True):
                values = actual.copy().view(np.float64)
                print(name, "SciPy", compare(name, x, values, pinned, False),
                      "mpmath", compare(name, x, values, truth, True))


if __name__ == "__main__":
    main()
