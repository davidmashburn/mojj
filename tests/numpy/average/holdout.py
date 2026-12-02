"""Compare shapes, finite words, exceptional classifications and errors with NumPy."""

import math
from pathlib import Path
import random
import subprocess
import tempfile
import warnings

import numpy as np


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
EXTREME = np.array([0, 1 << 63, 1, (1 << 63) + 1, 0x7FEFFFFFFFFFFFFF,
                    0x7FF0000000000000, 0xFFF0000000000000, 0x7FF0000000000031,
                    0xFFF8000000000123], dtype=np.uint64).view(np.float64)


def fixture(rng, shape, mode):
    size = math.prod(shape)
    if mode == 0:
        result = rng.normal(size=size)
    elif mode == 1:
        result = rng.choice([-2., -1., -0., 0., 1., 2.], size=size)
    elif mode == 2:
        result = rng.choice(EXTREME, size=size)
    else:
        result = np.ldexp(rng.uniform(-1., 1., size=size), rng.integers(-500, 501, size=size))
    return result.reshape(shape)


def encoded(a):
    return " ".join(map(str, a.shape)) + "/" + " ".join(map(str, a.ravel().view(np.int64)))


def main():
    rng = np.random.default_rng(31925)
    choice = random.Random(89312)
    cases, expected = [], []

    def add(y, axis, w, keep):
        cases.append("|".join(["all" if axis is None else str(axis), str(int(keep)),
                               encoded(y), "-" if w is None else encoded(w)]))
        try:
            result = np.asarray(np.average(y, axis=axis, weights=w, keepdims=keep))
        except ZeroDivisionError:
            expected.append("zero")
        except (IndexError, TypeError, ValueError):
            expected.append("error")
        else:
            expected.append(result)

    with warnings.catch_warnings(), np.errstate(all="ignore"):
        warnings.simplefilter("ignore", RuntimeWarning)
        for i in range(420):
            rank = choice.randrange(5)
            shape = tuple(choice.randrange(5) for _ in range(rank))
            if i < 8:
                shape = (1,) * (63 + i % 2)
            y = fixture(rng, shape, i % 4)
            for axis in dict.fromkeys([None, 0, -1, choice.randrange(max(1, len(shape))), -len(shape)-1]):
                alternatives = [None, fixture(rng, shape, choice.randrange(4)), np.array(1.0)]
                if axis is not None and -len(shape) <= axis < len(shape):
                    alternatives.append(fixture(rng, (shape[axis],), choice.randrange(4)))
                for w in alternatives:
                    add(y, axis, w, bool(choice.randrange(2)))
        for n in [7, 8, 9, 127, 128, 129, 257, 8191, 8192, 8193, 12001]:
            for shape, axis in [((n,), 0), ((3, n), -1), ((n, 3), 0)]:
                y = fixture(rng, shape, 0)
                for w_shape in (shape, (n,)):
                    w = fixture(rng, w_shape, 0)
                    add(y, axis, w, False)
        for x in EXTREME:
            for w in EXTREME:
                add(np.asarray(x), None, np.asarray(w), False)

    with tempfile.TemporaryDirectory() as tmp:
        binary = Path(tmp) / "average"
        for mode, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            HERE / "differential.mojo", "-o", binary], cwd=ROOT, check=True)
            lines = subprocess.check_output([binary], input="\n".join(cases), text=True).splitlines()
            atoms = errors = 0
            for i, (line, want) in enumerate(zip(lines, expected, strict=True)):
                if isinstance(want, str):
                    if want != line:
                        raise AssertionError((i, cases[i][:384], line[:384], want))
                    errors += 1
                    continue
                if "|" not in line:
                    raise AssertionError((i, cases[i][:384], line, want))
                shape, raw = line.split("|")
                got = np.array(list(map(int, raw.split())), dtype=np.int64).view(np.float64)
                assert tuple(map(int, shape.split())) == want.shape
                want = want.ravel()
                assert got.shape == want.shape
                same = (got.view(np.int64) == want.view(np.int64)) | (np.isnan(got) & np.isnan(want))
                if not np.all(same):
                    first = np.flatnonzero(~same)[0]
                    raise AssertionError((i, cases[i][:384], first, got[first], want[first]))
                atoms += len(got)
            print(f"{mode}: {len(cases)} averages, {errors} expected errors, {atoms} checked atoms")


if __name__ == "__main__":
    main()
