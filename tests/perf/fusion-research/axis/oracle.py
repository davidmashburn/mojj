"""Compare probe stdout with the pinned NumPy oracle after C-order normalization."""

import csv
import sys

import numpy as np


def sample(i, special):
    if special:
        if i % 17 == 1:
            return np.uint64(0x7FF8000000000017).view(np.float64)
        return np.inf if i % 17 == 2 else -0.0
    if i % 7 == 0:
        return 1e16
    if i % 7 == 3:
        return -1e16
    return ((i * 19) % 23 - 11) / 8


def main():
    assert np.__version__ == "2.5.5"
    cases = atoms = nans = 0
    with np.errstate(invalid="ignore"), open(sys.argv[1]) as f:
        for line in csv.reader(f):
            rows, cols, transpose, special, diff, axis, size, *bits = map(int, line)
            seq = np.array([sample(i, special) for i in range(rows * cols)])
            x = seq.reshape(cols, rows).T if transpose else seq.reshape(rows, cols)
            x = np.ascontiguousarray(x)
            b = np.array([-0.0 if special else (c % 5 - 2) / 4 for c in range(cols)])
            expected = np.diff(x + b, axis=diff).sum(axis=axis)
            actual = np.array(bits, dtype=np.uint64).view(np.float64)
            assert expected.shape == actual.shape == (size,)
            np.testing.assert_array_equal(np.isnan(expected), np.isnan(actual))
            mask = ~np.isnan(expected)
            np.testing.assert_array_equal(expected[mask].view(np.uint64), actual[mask].view(np.uint64))
            cases += 1
            atoms += size
            nans += int(np.isnan(expected).sum())
    print(f"NumPy {np.__version__}: {cases} cases, {atoms - nans} bitwise values, {nans} NaN classifications")


if __name__ == "__main__":
    main()
