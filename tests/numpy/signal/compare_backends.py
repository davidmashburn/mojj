"""Compare the M4 Accelerate build and forced direct fallback with independent oracles."""

import math
import subprocess
import tempfile
from pathlib import Path

import numpy as np


ROOT = Path(__file__).resolve().parents[3]
DRIVER = Path(__file__).with_name("differential.mojo")
WIDTHS = (1, 2, 3, 4, 7, 10, 11, 12, 13, 16, 31, 64, 129)


def input_pairs():
    rng = np.random.default_rng(10481031)
    for width in WIDTHS:
        for length in (width, width + 3):
            for pattern in ("ordinary", "mixed", "exceptional", "overflow", "subnormal"):
                x = rng.normal(size=length)
                y = rng.normal(size=width)
                if pattern == "mixed":
                    x = np.ldexp(x, rng.integers(-400, 401, size=length))
                    y = np.ldexp(y, rng.integers(-400, 401, size=width))
                elif pattern == "exceptional":
                    x[::5], x[1::9], y[::9], y[-1] = np.inf, -np.inf, 0., np.nan
                elif pattern == "overflow":
                    x = np.resize([1e308, 1e308, -1e308, -1e308], length)
                    y = np.ones(width)
                elif pattern == "subnormal":
                    tiny = np.nextafter(0., 1.)
                    x = np.resize([tiny, -0., -tiny, 0.], length)
                    y = np.resize([.5, 1., -.5], width)
                yield x, y
                yield y, x


def fused(x, y, total):
    # Python raises for invalid/overflowing finite FMA. Mojo returns the IEEE result.
    try:
        return math.fma(x, y, total)
    except ValueError:
        return math.nan
    except OverflowError:
        return math.copysign(math.inf, x * y)


def direct(x, y, mode, *, convolve):
    short_first = len(x) < len(y)
    if short_first:
        x, y = y, x
    if convolve:
        y = y[::-1]
    n, k = len(x), len(y)
    start, size = {
        "full": (0, n + k - 1), "same": ((k - 1) // 2, n), "valid": (k - 1, n - k + 1)
    }[mode]
    out = []
    for lag in range(start, start + size):
        total = 0.
        for i in range(max(0, lag - k + 1), min(n, lag + 1)):
            total = fused(x[i], y[i + k - 1 - lag], total)
        out.append(total)
    if short_first and not convolve:
        out.reverse()
    return np.asarray(out)


def encoded(array):
    return " ".join(str(value) for value in array.view(np.int64))


def expected_rows(x, y):
    for mode in ("full", "same", "valid"):
        yield "numpy", np.convolve(x, y, mode)
        yield "numpy", np.correlate(x, y, mode)
        yield "direct", direct(x, y, mode, convolve=True)
        yield "direct", direct(x, y, mode, convolve=False)


def main():
    assert np.__version__ == "2.5.5"
    pairs = list(input_pairs())
    inputs = "\n".join(f"{encoded(x)}|{encoded(y)}" for x, y in pairs)
    expected = [row for x, y in pairs for row in expected_rows(x, y)]
    for compiler, flags in (("default", []), ("contract=off", ["--fp-mode", "contract=off"])):
        with tempfile.TemporaryDirectory() as folder:
            binary = Path(folder) / "signal"
            subprocess.run(
                ["pixi", "run", "mojo", "build", *flags, "-I", "src", str(DRIVER), "-o", str(binary)],
                cwd=ROOT, check=True,
            )
            run = subprocess.run([binary], input=inputs, capture_output=True, check=True, text=True)
        counts = {"numpy": 0, "direct": 0}
        mismatches = dict.fromkeys(counts, 0)
        for (backend, want), row in zip(expected, run.stdout.splitlines(), strict=True):
            got = np.fromstring(row, sep=" ", dtype=np.uint64).view(np.float64)
            assert got.shape == want.shape
            wrong = (got.view(np.uint64) != want.view(np.uint64)) & ~(np.isnan(got) & np.isnan(want))
            counts[backend] += len(got)
            mismatches[backend] += np.count_nonzero(wrong)
        print(compiler, f"{len(pairs)} pairs", "outputs", counts, "mismatches", mismatches)
        assert not any(mismatches.values())


if __name__ == "__main__":
    with np.errstate(all="ignore"):
        main()
