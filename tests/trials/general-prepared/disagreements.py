"""Use the existing compiled dyad to recover log-CDF reference disagreements."""

from enum import Enum
import hashlib
from itertools import permutations
import json
from pathlib import Path
import platform
import statistics
import subprocess
import sys
from tempfile import TemporaryDirectory
from time import perf_counter_ns

import mpmath
import numpy as np
import scipy

from run import HERE, ROOT, build_binding

sys.path.insert(0, str(HERE.parent / "normal-log-cdf"))
from check import class_disagreements, corpus, references


class Layout(Enum):
    ORDINARY = "contiguous"
    SPACED = "every-other"


BLOCKS = 24
REPEATS = 32


def layout(table, kind):
    if kind is Layout.ORDINARY:
        return table
    out = np.full((len(table), 2 * table.shape[1]), np.nan)[:, ::2]
    out[:] = table
    return out


def verify(actual, expected):
    assert actual.dtype == expected.dtype == np.float64
    assert actual.shape == expected.shape
    np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))


def measure(fn):
    start = perf_counter_ns()
    for _ in range(REPEATS):
        fn()
    return perf_counter_ns() - start


def compare(call, prepared, mask, rows):
    # Keep the caller's Boolean predicate. Include conversion to the fixture's
    # required Float64 mask and construction of both descriptors in every call.
    flat = rows.reshape(-1)
    assert np.shares_memory(flat, rows)

    def inputs(selected):
        return (prepared.Buffer(selected.astype(np.float64), selected.shape),
                prepared.Buffer(flat, rows.shape))

    def compiled(selected=mask):
        result = call(*inputs(selected))
        return np.frombuffer(result.values, dtype=np.float64).reshape(result.shape)

    def snapshots():
        left, right = inputs(mask)
        return prepared._view(left), prepared._view(right)

    def indexed():
        return rows[mask]

    snapshot, original = rows.copy(), mask.copy()
    expected = indexed()
    first = compiled()
    verify(first, expected)
    for selection in (~mask, np.ones_like(mask), np.zeros_like(mask)):
        verify(compiled(selection), rows[selection])
    first[0, 0] = 42
    verify(compiled(), expected)
    verify(rows, snapshot)
    np.testing.assert_array_equal(mask, original)

    for fn in (compiled, indexed, snapshots):
        fn()
    timings = []
    orders = list(permutations((compiled, indexed, snapshots)))
    for i in range(BLOCKS):
        elapsed = {fn: measure(fn) for fn in orders[i % len(orders)]}
        timings.append([elapsed[compiled], elapsed[indexed], elapsed[snapshots]])
    verify(compiled(), expected)
    verify(rows, snapshot)
    np.testing.assert_array_equal(mask, original)
    return {
        "strides": rows.strides,
        "output_bytes": expected.nbytes,
        "output_sha256": hashlib.sha256(expected.tobytes()).hexdigest(),
        "block_ns_compiled_numpy_snapshots": timings,
        "median_ratio": statistics.median(a / b for a, b, _ in timings),
    }


def main():
    assert (np.__version__, scipy.__version__, mpmath.__version__) == ("2.5.5", "1.18.0", "1.3.0")
    with TemporaryDirectory() as tmp:
        target, library, wheel, build_ns, _ = build_binding(Path(tmp))
        sys.path.insert(0, str(target))
        import mojj as jj
        import prepared

        assert Path(jj.__file__).resolve().is_relative_to(target.resolve())
        for spelling in ("different # records", "different copy records"):
            try:
                jj.prepare(spelling)
            except ValueError as error:
                assert "unsupported scientific operation" in str(error), error
            else:
                raise AssertionError(spelling)
        start = perf_counter_ns()
        call = prepared.prepare_billable_rows(library)
        bind_ns = perf_counter_ns() - start

        x = corpus()
        mathematical, pinned = references(x)
        mask = class_disagreements(mathematical, pinned)
        rows = np.column_stack((x, mathematical, pinned))
        assert rows.shape == (28623, 3) and mask.sum() == 662
        results = {kind.value: compare(call, prepared, mask, layout(rows, kind)) for kind in Layout}
        sources = [HERE / name for name in (
            "disagreements.py", "prepared.py", "run.py", "bridge.mojo", "phrase.mojo",
        )]
        sources.append(HERE.parent / "normal-log-cdf/check.py")
        print(json.dumps({
            "revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
            "mojo": subprocess.check_output(["mojo", "--version"], text=True).strip(),
            "source_sha256": {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                              for p in sources},
            "bridge_sha256": hashlib.sha256(library.read_bytes()).hexdigest(),
            "host": [platform.system(), platform.release(), platform.machine(), platform.python_version()],
            "wheel_sha256": hashlib.sha256(wheel.read_bytes()).hexdigest(),
            "build_ns": build_ns, "bind_ns": bind_ns,
            "shape": rows.shape, "selected": int(mask.sum()), "repeats": REPEATS,
            "layouts": results,
        }, indent=2))


if __name__ == "__main__":
    main()
