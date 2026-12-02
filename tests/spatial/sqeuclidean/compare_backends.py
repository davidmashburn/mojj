"""Check the public Float64 result and forced scalar path with pinned oracles."""

import math
import subprocess
import tempfile
from pathlib import Path

import numpy as np
import scipy
from scipy.spatial.distance import sqeuclidean

ROOT = Path(__file__).resolve().parents[3]
DRIVER = Path(__file__).with_name("differential.mojo")


def pairs():
    yield "empty", np.empty(0), np.empty(0)
    yield "signed zero", np.array([-0., 0.]), np.array([0., -0.])
    yield "overflowing subtraction", np.array([np.finfo(float).max]), np.array([-np.finfo(float).max])
    yield "inf minus inf", np.array([1., np.inf]), np.array([2., np.inf])
    yield "nan after inf", np.array([np.inf, np.nan]), np.zeros(2)
    rng = np.random.default_rng(765939)
    for n in (1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 64, 127, 128, 129,
              255, 256, 257, 1025, 8191, 8192, 8193, 16385):
        x = rng.normal(size=2*n)
        y = rng.normal(size=2*n)
        # SciPy accepts strided and reversed views; Mojo accepts their logical elements.
        yield f"strided-{n}", x[1::2], y[::2]
        yield f"reversed-{n}", x[-1::-2], y[-2::-2]
        x = np.ldexp(x[:n], rng.integers(-400, 401, size=n))
        y = np.ldexp(y[:n], rng.integers(-400, 401, size=n))
        yield f"mixed-{n}", x, y
        yield f"cancel-{n}", x, np.nextafter(x, y)
        yield f"subnormal squares-{n}", rng.uniform(-1., 1., n) * 2.**-535, np.zeros(n)
    # Input order determines whether the same squared differences overflow.
    for n in (5, 9, 17, 33):
        for down in (1, 2, 4):
            for position in (0, 1, n//2, n-1):
                x = np.full(n, 2.**485)
                x[position] = (np.float64(2.**512).view(np.uint64) - np.uint64(down)).view(np.float64)
                yield f"near overflow-{n}-{down}-{position}", x, np.zeros(n)


def sequential(x, y):
    total = 0.
    for a, b in zip(x.tolist(), y.tolist(), strict=True):
        d = a - b
        try:
            total = math.fma(d, d, total)
        except OverflowError:
            total = math.inf
    return total


def encode(x):
    return " ".join(map(str, x.view(np.int64)))


def same(actual, expected):
    return actual == expected.view(np.uint64) or (
        np.isnan(np.uint64(actual).view(np.float64)) and np.isnan(expected)
    )


def main():
    assert (np.__version__, scipy.__version__) == ("2.5.5", "1.18.0")
    cases = list(pairs())
    inputs = "\n".join(f"{encode(x)}|{encode(y)}" for _, x, y in cases)
    with np.errstate(all="ignore"):
        expected = [(sqeuclidean(x, y), np.float64(sequential(x, y))) for _, x, y in cases]
    counts = [sum(not same(a.view(np.uint64), b) for a, b in expected),
              sum(np.isinf(a) != np.isinf(b) for a, b in expected)]
    print(f"{len(cases)} pairs, SciPy vs sequential FMA: {counts[0]} bit/class differences, "
          f"including {counts[1]} infinity-class differences")
    for compiler, flags in (("default", []), ("contract=off", ["--fp-mode", "contract=off"])):
        with tempfile.TemporaryDirectory() as scratch:
            binary = Path(scratch) / "sqeuclidean"
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src", str(DRIVER),
                            "-o", str(binary)], cwd=ROOT, check=True)
            result = subprocess.run([binary], input=inputs, text=True, capture_output=True, check=True)
        available, *outputs = result.stdout.splitlines()
        assert available in ("True", "False"), available
        if available == "True":
            assert np.__config__.CONFIG["Build Dependencies"]["blas"]["name"] == "accelerate"
        for (name, _, _), (provider, scalar), row in zip(cases, expected, outputs, strict=True):
            public, fallback = map(int, row.split())
            assert same(public, provider if available == "True" else scalar), (compiler, name, row, provider, scalar)
            assert same(fallback, scalar), (compiler, name, row, scalar)
        print(f"{compiler}: all {len(outputs)} public and forced-fallback results matched, "
              f"Accelerate available={available}")


if __name__ == "__main__":
    main()
