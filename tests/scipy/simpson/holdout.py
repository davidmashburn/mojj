"""Check shape and edge behavior against pinned SciPy and finite quadrature against exact weights."""

from fractions import Fraction
from pathlib import Path
import math
import random
import subprocess
import tempfile
import warnings

import numpy as np
import scipy
from scipy.integrate import simpson

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
TINY = float.fromhex('0x0.0000000000001p-1022')


def field(items):
    return " ".join(map(str, items))


def quadrature(y, dx):
    n = len(y)
    weights = [Fraction(0) for _ in y]
    for i in range(0, n - 2, 2):
        for j, w in enumerate((1, 4, 1)):
            weights[i + j] += Fraction(w, 3)
    if n == 2:
        weights = [Fraction(1, 2)] * 2
    elif n % 2 == 0:
        for j, w in enumerate((-1, 8, 5)):
            weights[n - 3 + j] += Fraction(w, 12)
    terms = [Fraction(float(v)) * w * Fraction(dx) for v, w in zip(y, weights)]
    return float(sum(terms)), float(sum(map(abs, terms)))


def fixtures(rng):
    for n in (1, 2, 3, 4, 5, 6, 15, 16, 17, 18, 255, 256, 257, 258, 259, 260):
        for shape in [(n,), (2, n), (n, 3)]:
            axis = 0 if shape[0] == n else 1
            count = math.prod(shape)
            for dx in (1., -0.03125, 1e-200, 1e200, TINY):
                y = np.array([rng.uniform(-4, 4) for _ in range(count)]).reshape(shape)
                yield y, axis - len(shape), dx
    for _ in range(180):
        shape = tuple(rng.randrange(5) for _ in range(rng.randrange(1, 6)))
        y = np.array([rng.uniform(-50, 50) for _ in range(math.prod(shape))]).reshape(shape)
        yield y, rng.randint(-len(shape)-1, len(shape)), rng.uniform(-3, 3)
    for n in range(1, 7):
        for value in (-0., math.nan, math.inf, -math.inf):
            for dx in (-0., -1., math.inf, math.nan):
                yield np.full(n, value), -1, dx
    largest = np.finfo(float).max
    for n in (2, 3, 4, 5, 6, 17, 128, 257, 259):
        for dx in (1e-308, -1e-210, TINY, .00001):
            y = np.asarray([rng.choice([-1., -.5, .25, 1.]) * largest for _ in range(2*n)])
            yield y.reshape(n, 2), 0, dx
            yield y.reshape(2, n), 1, dx
    yield np.array(1.), -1, 1.


def main():
    assert (np.__version__, scipy.__version__) == ("2.5.5", "1.18.0")
    rows, expected = [], []
    for y, axis, dx in fixtures(random.Random(1817)):
        dx_word = np.float64(dx).view(np.int64)
        rows.append("|".join((field(y.shape), str(axis), str(dx_word), field(y.ravel().view(np.int64)))))
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            try:
                reference = np.asarray(simpson(y, axis=axis, dx=dx))
            except (IndexError, ValueError):
                expected.append(None)
                continue
        lanes = np.moveaxis(y, axis, -1)
        exact = []
        for lane in lanes.reshape(math.prod(lanes.shape[:-1]), lanes.shape[-1]):
            exact.append(quadrature(lane, dx) if np.isfinite(lane).all() and math.isfinite(dx) else None)
        expected.append((reference, exact, dx, bool(np.any(np.abs(y) > 1e300))))
    with tempfile.TemporaryDirectory() as scratch:
        binary = Path(scratch) / "simpson"
        for mode, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            str(HERE / "differential.mojo"), "-o", str(binary)], cwd=ROOT, check=True)
            answers = subprocess.run([binary], input="\n".join(rows), text=True, capture_output=True, check=True)
            counts = dict(lanes=0, errors=0, extreme_differences=0)
            for i, (line, want) in enumerate(zip(answers.stdout.splitlines(), expected, strict=True)):
                if want is None:
                    assert line == "error", (i, line)
                    counts["errors"] += 1
                    continue
                oracle, exact, dx, huge_ordinates = want
                shape, words = line.split("|")
                assert tuple(map(int, shape.split())) == oracle.shape
                actual = np.array([int(w) for w in words.split()], dtype=np.int64).view(np.float64)
                for x, ref, ideal in zip(actual, oracle.ravel(), exact, strict=True):
                    counts["lanes"] += 1
                    if ideal is None:
                        assert (np.isnan(x) and np.isnan(ref)) or x.view(np.int64) == ref.view(np.int64), (i, x, ref)
                    else:
                        truth, magnitude = ideal
                        budget = max(4 * TINY, 16 * math.ulp(magnitude))
                        assert abs(x - truth) <= budget, (i, x, truth, budget)
                        if not abs(x - ref) <= budget:
                            assert huge_ordinates or (dx != 0 and (abs(dx) > 1e100 or abs(dx) < 1e-100)), (i, x, ref, budget)
                            counts["extreme_differences"] += 1
            print(mode, len(rows), counts)


if __name__ == "__main__":
    main()
