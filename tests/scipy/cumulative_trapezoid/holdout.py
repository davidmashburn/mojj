"""Compare compiled kernels with SciPy 1.18, an ordered scalar scan, and exact rational prefixes.

Build differential.mojo in default and --fp-mode contract=off modes, then pass
both binary paths to this program under NumPy 2.5.5 and SciPy 1.18.0.
"""

from collections import Counter
from fractions import Fraction
import math
import subprocess
import sys

import numpy as np
import scipy
from scipy.integrate import cumulative_trapezoid


def cases():
    rng = np.random.default_rng(0x7A4F)
    huge = np.finfo(np.float64).max
    tiny = np.nextafter(0.0, 1.0)
    for grid in ([3, 2, 2, -1, 9, -3], [-4, 0, 0, 4, 3, 7]):
        x = np.array(grid, dtype=np.float64)
        for axis in [-1, 0, 1]:
            # Trapezoids integrate each affine lane exactly, including reversals.
            y = np.moveaxis(np.stack([2*x + 3, x - 5, 8 - 3*x]), -1, axis)
            for initial in [None, 0.0, -0.0]:
                yield y, x, axis, initial, "exact"
    for shape in [(), (0,), (1,), (2,), (3, 0, 2), (2, 1, 3), (2, 4, 3, 6),
                  (1,)*62 + (2, 4), (4,) + (1,)*62 + (2,)]:
        y = np.arange(math.prod(shape), dtype=np.float64).reshape(shape)
        for axis in dict.fromkeys([-len(shape)-1, -len(shape), -1, 0, min(len(shape)-1, 1), len(shape)]):
            n = shape[axis] if -len(shape) <= axis < len(shape) else 2
            for grid in [1.0, -0.0, np.arange(n, dtype=float), np.ones(n+1), np.empty(0)]:
                for initial in [None, -0.0, 1.0]:
                    yield y, grid, axis, initial, "ordinary"
    for y in [[huge, huge], [1., 1.], [huge, -huge, -huge, huge],
              [.25, .25], [0., -0., -0.], [-0., -0., -0.],
              [tiny, 2*tiny, -tiny, 11*tiny], [huge, 1., -huge, 1.],
              [np.inf, -np.inf, 0., 2.], [np.nan, -0., 3.]]:
        for dx in [0., -0., 1., .5, np.nextafter(.5, 1.), tiny, huge, np.inf, np.nan,
                   np.resize(np.array([-huge, huge]), len(y))]:
            for initial in [None, -0.]:
                yield np.array(y, dtype=float), dx, -1, initial, "extreme"
    # Exact panels are 2**53, 1, -2**53. The intermediate prefix rounds away 1.
    yield np.array([2.**54, 0., 2., 0.]), np.array([0., 1., 2., 2. - 2.**53]), -1, None, "extreme"
    for length in [2, 3, 15, 16, 17, 31, 63, 127, 128, 129, 257]:
        for axis in [0, 1, 2]:
            shape = [2, 3, 4]
            shape[axis] = length
            y = rng.standard_normal(shape)
            x = rng.normal(size=length)
            for grid in (np.float64(-1.25), x):
                for initial in (None, -0.):
                    yield y, grid, axis, initial, "ordinary"
    for _ in range(70):
        y = rng.integers(0, 2**64, size=(3, 11), dtype=np.uint64).view(np.float64)
        x = rng.integers(0, 2**64, size=11, dtype=np.uint64).view(np.float64)
        yield y, x, -1, None, "extreme"


def scalar_scan(y, grid, axis, initial):
    moved = np.moveaxis(y, axis, -1)
    n = moved.shape[-1]
    out = np.empty(moved.shape[:-1] + (n - (initial is None),), dtype=np.float64)
    for indices in np.ndindex(moved.shape[:-1]):
        lane = moved[indices]
        output = out[indices]
        if initial is not None:
            output[0] = initial
        for i in range(n - 1):
            dx = (float(grid[i+1]) - float(grid[i])) if np.ndim(grid) else float(grid)
            panel = dx * (float(lane[i+1]) + float(lane[i])) / 2.0
            total = panel if i == 0 else total + panel
            output[i + int(initial is not None)] = total
    return np.moveaxis(out, -1, axis)


def exact_scan(lane, grid):
    total = Fraction()
    for i in range(len(lane)-1):
        dx = (Fraction(grid[i+1]) - Fraction(grid[i])) if np.ndim(grid) else Fraction(grid)
        total += dx * (Fraction(lane[i+1]) + Fraction(lane[i])) / 2
        try:
            yield float(total)
        except OverflowError:
            yield math.inf if total > 0 else -math.inf


def bits(array):
    return " ".join(map(str, np.asarray(array, dtype=np.float64).flatten().view(np.int64)))


def same(actual, target):
    return np.all((np.isnan(actual) & np.isnan(target)) | (actual.view(np.int64) == target.view(np.int64)))


def main():
    assert np.__version__ == "2.5.5" and scipy.__version__ == "1.18.0"
    data = list(cases())
    rows, expected = [], []
    stats = Counter()
    with np.errstate(all="ignore"):
        for y, grid, axis, initial, kind in data:
            explicit = np.ndim(grid) != 0
            rows.append("|".join([" ".join(map(str, y.shape)), bits(y), str(axis),
                                  "*" if initial is None else bits(initial),
                                  "x" if explicit else "dx", bits(grid)]))
            try:
                result = cumulative_trapezoid(y, x=grid if explicit else None, dx=1. if explicit else grid,
                                              axis=axis, initial=initial)
            except (IndexError, ValueError):
                expected.append(None)
                stats["errors"] += 1
                continue
            reference = scalar_scan(y, grid, axis, initial)
            assert reference.shape == result.shape and same(reference, result)
            expected.append(result)
            stats["valid arrays"] += 1
            stats["output atoms"] += result.size
            if kind == "exact" or (kind == "extreme" and y.ndim == 1
                                   and np.isfinite(y).all() and np.isfinite(grid).all()):
                lanes = np.moveaxis(y, axis, -1).reshape(-1, y.shape[axis])
                out = np.moveaxis(result, axis, -1).reshape(len(lanes), -1)
                for lane, prefixes in zip(lanes, out, strict=True):
                    for target, actual in zip(exact_scan(lane, grid), prefixes[int(initial is not None):], strict=True):
                        if kind == "exact":
                            assert target == actual
                            stats["exact affine prefixes"] += 1
                        elif math.isfinite(target) and not math.isfinite(actual):
                            stats["finite exact, nonfinite ordered prefix"] += 1
                        elif math.isfinite(target) and target != actual:
                            stats["finite exact, rounded prefix differs"] += 1
    for binary in sys.argv[1:]:
        output = subprocess.run([binary], input="\n".join(rows), text=True, capture_output=True, check=True)
        for i, (line, target) in enumerate(zip(output.stdout.splitlines(), expected, strict=True)):
            if target is None:
                assert line == "error", (binary, i, line)
                continue
            shape, atom_bits = line.split("|")
            assert tuple(map(int, shape.split())) == target.shape, (binary, i, shape, target.shape)
            actual = np.array([int(b) for b in atom_bits.split()], dtype=np.int64).view(np.float64)
            assert same(actual, target.ravel()), (binary, i, data[i], actual, target)
        print(binary, len(data), "cases", dict(sorted(stats.items())))


if __name__ == "__main__":
    main()
