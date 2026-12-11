#!/usr/bin/env python3
"""Compare real Mojj column calls with pinned SciPy CSR @ feature matrices."""

import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
import json
from pathlib import Path
import platform
import subprocess

import numpy as np
import scipy
from scipy.sparse import csr_array


NUMPY_VERSION = "2.5.5"
SCIPY_VERSION = "1.18.0"
VERTICES = 7
DATA = np.array([2, -1, 1, 4, 1, -2, 1, 2, -1], dtype=np.float64)
INDICES = np.array([3, 1, 3, 0, 2, 2, 0, 1, 5], dtype=np.int64)
INDPTR = np.array([0, 3, 3, 5, 7, 7, 9, 9], dtype=np.int64)
FEATURES = np.array([
    [1, 10, -2], [2, -3, 7], [-1, 4, 8], [5, 0, -4],
    [11, 13, 17], [3, -2, 6], [19, 23, 29],
], dtype=np.float64)
# Independent hand calculation, not a second traversal of the CSR fixture:
# [3*X3-X1, 0, 4*X0+X2, X0-2*X2, 0, 2*X1-X5, 0].
EXPECTED = np.array([
    [13, 3, -19], [0, 0, 0], [3, 44, 0], [3, 2, -18],
    [0, 0, 0], [1, -4, 8], [0, 0, 0],
], dtype=np.float64)


class Status(str, Enum):
    OK = "ok"
    ERROR = "error"


@dataclass
class Case:
    name: str
    vertices: int
    data: np.ndarray
    indices: np.ndarray
    indptr: np.ndarray
    features: np.ndarray
    shape: tuple[int, int]
    expected: np.ndarray | None
    error: str | None


def case(name, features=FEATURES, expected=EXPECTED, *, vertices=VERTICES,
         data=DATA, indices=INDICES, indptr=INDPTR, shape=None, error=None):
    return Case(name, vertices, data.copy(), indices.copy(), indptr.copy(),
                features.copy(), features.shape if shape is None else shape,
                None if error else expected.copy(), error)


def cases():
    yield case("graph-3")
    for count in (0, 1, 2):
        yield case(f"graph-{count}", FEATURES[:, :count], EXPECTED[:, :count])
    yield case("third-channel-only", FEATURES[:, 2:3], EXPECTED[:, 2:3])
    order = [2, 0, 1]
    yield case("channel-order", FEATURES[:, order], EXPECTED[:, order])

    # Relabel BOTH graph axes and feature rows without forming a dense graph.
    order = [6, 3, 0, 5, 1, 4, 2]  # new vertex -> old vertex
    inverse = {old: new for new, old in enumerate(order)}
    data, indices, indptr = [], [], [0]
    for old in order:
        start, end = INDPTR[old:old + 2]
        data.extend(DATA[start:end])
        indices.extend(inverse[int(col)] for col in INDICES[start:end])
        indptr.append(len(data))
    yield case("vertex-order", FEATURES[order], EXPECTED[order],
               data=np.array(data), indices=np.array(indices, dtype=np.int64),
               indptr=np.array(indptr, dtype=np.int64))

    # Reverse storage inside each row; exact integers make addition order moot.
    data, indices = DATA.copy(), INDICES.copy()
    for start, end in zip(INDPTR[:-1], INDPTR[1:]):
        data[start:end] = data[start:end][::-1]
        indices[start:end] = indices[start:end][::-1]
    yield case("edge-storage-order", data=data, indices=indices)
    isolated = FEATURES.copy()
    isolated[[4, 6]] = [[-101, 103, -107], [109, -113, 127]]
    yield case("isolated-features-changed", isolated)
    yield case("edgeless", expected=np.zeros_like(EXPECTED), data=DATA[:0],
               indices=INDICES[:0], indptr=np.zeros(VERTICES + 1, dtype=np.int64))
    for count in (0, 3):
        empty = np.empty((0, count), dtype=np.float64)
        yield case(f"no-vertices-{count}", empty, empty, vertices=0,
                   data=DATA[:0], indices=INDICES[:0], indptr=INDPTR[:1])

    yield case("wrong-feature-rows", FEATURES[:-1], error="feature rows")
    yield case("short-feature-storage", FEATURES.ravel()[:-1], shape=(7, 3),
               error="feature storage")
    yield case("long-feature-storage", np.append(FEATURES.ravel(), 99.),
               shape=(7, 3), error="feature storage")
    yield case("negative-vertices", vertices=-1, error="nonnegative")
    yield case("negative-feature-rows", shape=(-1, 3), error="nonnegative")
    yield case("negative-channels", shape=(7, -1), error="nonnegative")
    yield case("wrong-feature-rows-0", FEATURES[:-1, :0], error="feature rows")
    yield case("nonempty-feature-storage-0", np.array([1.]), shape=(7, 0),
               error="feature storage")
    bad_indices = INDICES.copy()
    bad_indices[0] = VERTICES
    yield case("bad-column-0", FEATURES[:, :0], indices=bad_indices,
               error="column index")
    bad_indptr = INDPTR.copy()
    bad_indptr[-1] += 1
    yield case("bad-offset-0", FEATURES[:, :0], indptr=bad_indptr,
               error="final row offset")


def snapshot(arrays):
    return [(a.shape, a.dtype.str, a.tobytes()) for a in arrays]


def exact(actual, expected):
    assert actual.shape == expected.shape, (actual.shape, expected.shape)
    assert actual.dtype == expected.dtype == np.dtype(np.float64)
    # Includes the sign of zero; the fixture has exact finite integer sums.
    np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))


def encoded(values):
    return " ".join(map(str, values.ravel()))


def record(c):
    return "|".join((str(c.vertices), *(str(n) for n in c.shape),
                     encoded(c.data.view(np.int64)), encoded(c.indices),
                     encoded(c.indptr), encoded(c.features.view(np.int64))))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runners", nargs="+", type=Path)
    args = parser.parse_args()
    if (np.__version__, scipy.__version__) != (NUMPY_VERSION, SCIPY_VERSION):
        raise SystemExit(f"Use NumPy {NUMPY_VERSION} / SciPy {SCIPY_VERSION}")
    fixtures = list(cases())
    assert len({c.name for c in fixtures}) == len(fixtures)
    inputs = [(c.data, c.indices, c.indptr, c.features) for c in fixtures]
    before = [snapshot(arrays) for arrays in inputs]
    for c in fixtures:
        if c.error:
            # Corrupt CSR never reaches SciPy's low-level sparse multiplication.
            continue
        matrix = csr_array((c.data, c.indices, c.indptr),
                           shape=(c.vertices, c.vertices), copy=True)
        # The oracle must retain duplicates and the original storage order.
        exact(matrix.data, c.data)
        np.testing.assert_array_equal(matrix.indices, c.indices)
        np.testing.assert_array_equal(matrix.indptr, c.indptr)
        arrays = (matrix.data, matrix.indices, matrix.indptr, c.features)
        saved = snapshot(arrays)
        reference = matrix @ c.features.reshape(c.shape)
        exact(reference, c.expected)
        assert snapshot(arrays) == saved, c.name
        assert not any(np.shares_memory(reference, a) for a in arrays), c.name

    payload = "\n".join(record(c) for c in fixtures) + "\n"
    runs = []
    for runner in args.runners:
        result = subprocess.run([str(runner.resolve())], input=payload, text=True,
                                capture_output=True, check=True, timeout=60)
        lines = result.stdout.splitlines()
        assert len(lines) == len(fixtures), (runner.name, result.stdout, result.stderr)
        for c, line in zip(fixtures, lines, strict=True):
            fields = line.split("|")
            status = Status(fields[0])
            if c.error:
                assert status is Status.ERROR and c.error in "|".join(fields[1:]), (c.name, line)
                continue
            assert status is Status.OK, (c.name, line)
            assert len(fields) == 4, (c.name, line)
            assert (int(fields[1]), int(fields[2])) == c.expected.shape, (c.name, line)
            actual = np.array(fields[3].split(), dtype=np.uint64).view(np.float64)
            exact(actual.reshape(c.expected.shape), c.expected)
        runs.append({"runner": runner.name, "outcome": "PASS",
                     "valid_matrices": sum(c.error is None for c in fixtures),
                     "rejected_shapes_or_descriptors": sum(c.error is not None for c in fixtures),
                     "verified_feature_values": sum(c.expected.size for c in fixtures if c.error is None)})
    assert [snapshot(arrays) for arrays in inputs] == before, "Python inputs changed"
    print(json.dumps({
        "captured_at_utc": datetime.now(timezone.utc).isoformat(),
        "python": platform.python_version(), "numpy": np.__version__,
        "scipy": scipy.__version__, "platform": platform.system(),
        "machine": platform.machine(), "runs": runs,
        "valid_cases": [c.name for c in fixtures if c.error is None],
        "rejected_cases": [c.name for c in fixtures if c.error is not None],
    }, indent=2))


if __name__ == "__main__":
    main()
