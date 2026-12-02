"""Compare compiled CSR runners against SciPy 1.18.0 and a structural model.

From the repository root, run the final command with the pinned oracle Python.
    pixi run mojo build -I src tests/scipy/csr/differential.mojo -o /tmp/csr-default
    pixi run mojo build --fp-mode contract=off -I src tests/scipy/csr/differential.mojo -o /tmp/csr-strict
    python tests/scipy/csr/holdout.py /tmp/csr-default /tmp/csr-strict
"""

import ctypes
import ctypes.util
import subprocess
import sys

import numpy as np
import scipy
from scipy.sparse import csr_array


def layouts():
    rng = np.random.default_rng(820407)
    special = np.array([0, 1 << 63, 1, (1 << 63) + 1, 0x7ff0000000000000,
                        0xfff0000000000000, 0x7ff0000000000023, 0xfff8000000000042,
                        0x7fefffffffffffff, 0xffefffffffffffff], dtype=np.uint64).view(np.float64)
    for rows, cols in [(0, 0), (0, 5), (3, 0), (1, 1), (1, 8), (7, 1), (2, 3), (17, 19),
                       (33, 37), (2, 257), (129, 3)]:
        for rep in range(20):
            counts = rng.integers(0, 2*min(cols, 12)+1, size=rows)
            ptr = np.r_[0, np.cumsum(counts)].astype(np.int64)
            idx = rng.integers(0, max(1, cols), size=ptr[-1])
            if rep % 2:
                for a, b in zip(ptr[:-1], ptr[1:]):
                    idx[a:b].sort()
            for data, x in [
                (rng.normal(size=ptr[-1]), rng.normal(size=cols)),
                (rng.bit_generator.random_raw(ptr[-1]).view(np.float64), rng.choice(special, cols)),
                (rng.choice(special, ptr[-1]), rng.bit_generator.random_raw(cols).view(np.float64)),
                (rng.integers(-9, 10, ptr[-1]).astype(float), rng.integers(-7, 8, cols).astype(float)),
            ]:
                yield rows, cols, data, idx, ptr, x
            yield rows, cols, np.r_[data, np.nan], np.r_[idx, -1], ptr, x
            # Reject corrupt descriptors against a safe model; they are never
            # passed to low-level SciPy multiplication or to its constructor.
            x = np.zeros(cols)
            data = np.zeros(ptr[-1])
            yield rows + 1, cols, data, idx, ptr, x
            yield rows, cols + 1, data, idx, ptr, x
            if ptr[-1]:
                yield rows, cols, data[:-1], idx, ptr, x
                bad = idx.copy()
                bad[-1] = (-1, cols, np.iinfo(np.int64).min, np.iinfo(np.int64).max)[rep % 4]
                yield rows, cols, data, bad, ptr, x
            bad = ptr.copy()
            bad[0] = 1
            yield rows, cols, data, idx, bad, x
            if rows > 1:
                bad = ptr.copy()
                bad[1] = int(ptr[-1]) + 1 if rep % 2 else -1
                yield rows, cols, data, idx, bad, x


def sparse_fixture():
    # A short-row sparse operator with empty boundary rows and three samples
    # from distant columns in each occupied row.
    rows, cols = 4096, 8192
    counts = np.where(np.arange(rows) % 8 == 0, 0, 3)
    ptr = np.r_[0, np.cumsum(counts)].astype(np.int64)
    occupied = np.flatnonzero(counts)
    idx = (13 * occupied[:, None] + np.array([203, 17, 601])).ravel() % cols
    data = np.tile(np.array([2., -1., 4.]), len(occupied))
    x = (np.arange(cols) % 13 - 4).astype(float)
    matrix = csr_array((data, idx, ptr), shape=(rows, cols))
    exact = np.zeros(rows)
    for r in occupied:
        # Integer arithmetic supplies an independent exact result.
        exact[r] = sum(w * int(x[(13*r + c) % cols])
                       for w, c in [(2, 203), (-1, 17), (4, 601)])
    np.testing.assert_array_equal(matrix @ x, exact)
    assert len(data) == 10_752 and rows*cols == 33_554_432
    return rows, cols, data, idx, ptr, x


def valid(rows, cols, data, idx, ptr, x):
    # A row layout is a partition of the logical entries into nonnegative row
    # widths. Check differences as Python integers without offset indexing.
    p = list(map(int, ptr))
    return (rows >= 0 and cols == len(x) and len(p) == rows + 1
            and len(data) == len(idx) and p[0] == 0 and 0 <= p[-1] <= len(data)
            and all(right >= left for left, right in zip(p, p[1:]))
            and all(0 <= col < cols for col in idx[:p[-1]]))


def encoded(values):
    return " ".join(map(str, values))


def fused_rows(rows, data, indices, indptr, x, fma):
    return np.array([fused_row(data[start:end], indices[start:end], x, fma)
                     for start, end in zip(indptr[:rows], indptr[1:])])


def fused_row(values, columns, x, fma):
    total = 0.
    for value, col in zip(values, columns):
        total = fma(value, x[col], total)
    return total


def main(runners):
    if (scipy.__version__, np.__version__) != ("1.18.0", "2.5.5") or not runners:
        raise SystemExit("Use SciPy 1.18.0 / NumPy 2.5.5 and pass at least one compiled runner path")
    epsilon = 2. ** -27
    probe = csr_array(([-1., 1. + epsilon], [0, 1], [0, 2]), shape=(1, 2))
    fused_scipy = (probe @ [1., 1. - epsilon])[0] == -epsilon * epsilon
    print("SciPy CSR accumulation:", "fused" if fused_scipy else "split; checking fused row oracle")
    fma = ctypes.CDLL(ctypes.util.find_library("m")).fma
    fma.restype = ctypes.c_double
    fma.argtypes = [ctypes.c_double] * 3
    records = []
    expected = []
    for rows, cols, data, idx, ptr, x in [*layouts(), sparse_fixture()]:
        records.append("|".join((str(rows), str(cols), encoded(data.view(np.int64)), encoded(idx),
                                 encoded(ptr), encoded(x.view(np.int64)))))
        result = None
        if valid(rows, cols, data, idx, ptr, x):
            matrix = csr_array((data, idx, ptr), shape=(rows, cols))
            result = matrix @ x
            if not fused_scipy:
                result = fused_rows(rows, data, idx, ptr, x, fma)
        expected.append(result)
    for runner in runners:
        response = subprocess.run([runner], input="\n".join(records)+"\n", text=True,
                                  capture_output=True, check=True)
        for i, (line, want) in enumerate(zip(response.stdout.splitlines(), expected, strict=True)):
            status, values = line.split("|")
            if want is None:
                assert status == "error", (i, records[i], line)
                continue
            assert status == "ok", (i, line)
            got = np.array(values.split(), dtype=np.uint64)
            nan = np.isnan(want)
            assert (got.shape == want.shape and np.array_equal(got[~nan], want.view(np.uint64)[~nan])
                    and np.isnan(got[nan].view(np.float64)).all()
                    and ((got[nan] & np.uint64(1 << 51)) != 0).all()), (i, records[i][:200], got, want)
        success = sum(x is not None for x in expected)
        print(f"{runner}: {success} valid products, {len(records)-success} rejected descriptors, "
              f"{sum(len(x) for x in expected if x is not None)} verified rows")


if __name__ == "__main__":
    main(sys.argv[1:])
