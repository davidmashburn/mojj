#!/usr/bin/env python3
"""Check a native graph-feature VJP/SGD step against edges and pinned SciPy."""

import argparse
from dataclasses import dataclass, replace
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
from pathlib import Path
import platform
import subprocess
import sys

import numpy as np
import scipy
from scipy.sparse import csr_array


TRIAL = Path(__file__).resolve().parent
ROOT = TRIAL.parents[2]
# Reuse the checked-in forward fixture, exact comparison, and transport helpers.
spec = importlib.util.spec_from_file_location(
    "s4_forward_fixture", TRIAL.parent / "sparse-features" / "check.py",
)
forward = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = forward
spec.loader.exec_module(forward)
exact, snapshot, encoded, Status = forward.exact, forward.snapshot, forward.encoded, forward.Status
RATE = 1. / 64.
SQUARE_CASE = "square-3"
FORWARD_SEED_CASE = "wrong-orientation-forward"
MORE_SOURCES_CASE = "sources-more-than-targets"
MORE_TARGETS_CASE = "targets-more-than-sources"
EMPTY_TARGET_SEEDS_CASE = "empty-target-seeds-changed"
ISOLATED_SOURCE_FEATURES_CASE = "isolated-source-features-changed"
FINITE_DIFFERENCE_CASES = frozenset((SQUARE_CASE, MORE_SOURCES_CASE, MORE_TARGETS_CASE))
# Literal (target, source, weight) edges: independent of CSR/transpose traversal.
EDGES = ((0, 3, 2), (0, 1, -1), (0, 3, 1), (2, 0, 4), (2, 2, 1),
         (3, 2, -2), (3, 0, 1), (5, 1, 2), (5, 5, -1))
SEED = np.array([
    [2, -1, 3], [-4, 5, -2], [1, 3, -5], [-2, 4, 1],
    [7, -3, 2], [3, -2, 4], [-6, 1, 5],
], dtype=np.float64)
# Hand calculation: [4G2+G3, -G0+2G5, G2-2G3, 3G0, 0, -G5, 0].
HAND_GRADIENT = np.array([
    [2, 16, -19], [4, -3, 5], [5, -5, -7], [6, -3, 9],
    [0, 0, 0], [-3, 2, -4], [0, 0, 0],
], dtype=np.float64)


@dataclass
class Case:
    name: str
    targets: int
    sources: int
    channels: int
    feature_rows: int
    seed_rows: int
    edges: tuple
    data: np.ndarray
    indices: np.ndarray
    indptr: np.ndarray
    features: np.ndarray
    seed: np.ndarray
    target: np.ndarray
    error: str | None = None


def edge_forward(c, features):
    result = np.zeros((c.targets, c.channels), dtype=np.float64)
    for target, source, weight in c.edges:
        result[target] += weight * features[source]
    return result


def edge_pullback(c, seed):
    result = np.zeros((c.sources, c.channels), dtype=np.float64)
    for target, source, weight in c.edges:
        result[source] += weight * seed[target]
    return result


def packed(edges, targets):
    data, indices, indptr = [], [], [0]
    for target in range(targets):
        for t, source, weight in edges:
            if t == target:
                data.append(weight)
                indices.append(source)
        indptr.append(len(data))
    return (np.array(data, dtype=np.float64), np.array(indices, dtype=np.int64),
            np.array(indptr, dtype=np.int64))


def case(name, *, targets=7, sources=7, edges=EDGES, features=forward.FEATURES, seed=SEED):
    features, seed = features.copy(), seed.copy()
    assert features.shape[0] == sources and seed.shape == (targets, features.shape[1])
    c = Case(name, targets, sources, features.shape[1], sources, targets,
             tuple(edges), *packed(edges, targets), features, seed, None)
    # Fixed synthetic training targets, derived by the independent edge model.
    # Native training must form the residual from prediction/target itself.
    c.target = edge_forward(c, features) - seed
    return c


def cases():
    base = case(SQUARE_CASE)
    exact(base.data, forward.DATA)
    np.testing.assert_array_equal(base.indices, forward.INDICES)
    np.testing.assert_array_equal(base.indptr, forward.INDPTR)
    exact(edge_forward(base, base.features), forward.EXPECTED)
    exact(edge_pullback(base, base.seed), HAND_GRADIENT)
    yield base
    # A*G is dimensionally legal here but is the wrong backward orientation.
    yield case(FORWARD_SEED_CASE, features=SEED)
    rectangle = case(MORE_SOURCES_CASE, targets=5, sources=7,
                     edges=EDGES[:7], seed=SEED[:5])
    yield rectangle
    yield case(MORE_TARGETS_CASE, targets=7, sources=5,
               edges=tuple((s, t, w) for t, s, w in EDGES[:7]),
               features=forward.FEATURES[:5])
    for count in (0, 1, 2):
        yield case(f"rectangle-{count}-channels", targets=5, sources=7,
                   edges=EDGES[:7], features=forward.FEATURES[:, :count], seed=SEED[:5, :count])
    yield case("third-channel-only", features=forward.FEATURES[:, 2:3], seed=SEED[:, 2:3])
    order = [2, 0, 1]
    yield case("channel-order", features=forward.FEATURES[:, order], seed=SEED[:, order])
    yield case("reversed-edge-storage", edges=EDGES[::-1])
    yield case("negated-seed", seed=-SEED)
    isolated = SEED.copy()
    isolated[[1, 4, 6]] = [[101, -103, 107], [-109, 113, -127], [131, -137, 139]]
    yield case(EMPTY_TARGET_SEEDS_CASE, seed=isolated)
    features = forward.FEATURES.copy()
    features[[4, 6]] = [[-101, 103, -107], [109, -113, 127]]
    yield case(ISOLATED_SOURCE_FEATURES_CASE, features=features)
    # Explicit stored zero is retained, not converted into an absent entry.
    yield case("explicit-zero-edge", edges=(*EDGES, (4, 6, 0)))
    yield replace(base, name="ignored-trailing-storage",
                  data=np.append(base.data, 991.), indices=np.append(base.indices, -123))
    yield case("edgeless", targets=5, sources=7, edges=(), seed=SEED[:5])
    yield case("no-sources", targets=3, sources=0, edges=(),
               features=np.empty((0, 3)), seed=SEED[:3])
    yield case("no-targets", targets=0, sources=4, edges=(),
               features=forward.FEATURES[:4], seed=np.empty((0, 3)))
    for count in (0, 3):
        yield case(f"no-nodes-{count}-channels", targets=0, sources=0, edges=(),
                   features=np.empty((0, count)), seed=np.empty((0, count)))

    def invalid(name, error, original=base, **changes):
        return replace(original, name=name, error=error, **changes)

    for name, changes in (
        ("negative-target-count", {"targets": -1}),
        ("negative-source-count", {"sources": -1}),
        ("negative-feature-rows", {"feature_rows": -1}),
        ("negative-seed-rows", {"seed_rows": -1}),
        ("negative-channels", {"channels": -1}),
    ):
        yield invalid(name, "nonnegative", **changes)
    yield invalid("wrong-feature-rows", "feature rows", feature_rows=6)
    yield invalid("wrong-seed-rows", "feature rows", seed_rows=6)
    for field in ("features", "seed", "target"):
        flat = getattr(base, field).ravel()
        yield invalid(f"short-{field}", "feature storage", **{field: flat[:-1]})
        yield invalid(f"long-{field}", "feature storage", **{field: np.append(flat, 99.)})
    zero = case("zero-channel-invalid-base", features=forward.FEATURES[:, :0], seed=SEED[:, :0])
    yield invalid("wrong-feature-rows-0", "feature rows", zero, feature_rows=6)
    yield invalid("wrong-seed-rows-0", "feature rows", zero, seed_rows=6)
    for field in ("features", "seed", "target"):
        yield invalid(f"nonempty-{field}-0", "feature storage", zero, **{field: np.array([1.])})
    yield invalid("short-indptr", "indptr length", indptr=base.indptr[:-1])
    yield invalid("unequal-data-indices", "equal length", indices=base.indices[:-1])
    bad = base.indptr.copy()
    bad[0] = 1
    yield invalid("nonzero-first-offset", "start at zero", indptr=bad)
    for end in (-1, len(base.data) + 1):
        bad = base.indptr.copy()
        bad[-1] = end
        yield invalid(f"bad-final-offset-{end}", "final row offset", zero, indptr=bad)
    bad = base.indptr.copy()
    bad[2] = 2
    yield invalid("decreasing-offset", "nondecreasing", zero, indptr=bad)
    for column in (-1, base.sources):
        bad = base.indices.copy()
        bad[0] = column
        yield invalid(f"bad-column-{column}-0", "column index", zero, indices=bad)


def arrays(c):
    return c.data, c.indices, c.indptr, c.features, c.seed, c.target


def record(c):
    return "|".join((str(c.targets), str(c.sources), str(c.feature_rows),
                     str(c.seed_rows), str(c.channels), encoded(c.data.view(np.int64)),
                     encoded(c.indices), encoded(c.indptr), encoded(c.features.view(np.int64)),
                     encoded(c.seed.view(np.int64)), encoded(c.target.view(np.int64))))


def decoded(field, shape):
    return np.array(field.split(), dtype=np.uint64).view(np.float64).reshape(shape)


def loss(c, features):
    residual = edge_forward(c, features) - c.target
    return float(np.sum(residual * residual) / 2.)


def finite_difference(c):
    # Independent edge-only quadratic loss; dyadic h keeps this fixture exact.
    result = np.empty_like(c.features)
    h = 1. / 128.
    for index in np.ndindex(c.features.shape):
        above, below = c.features.copy(), c.features.copy()
        above[index] += h
        below[index] -= h
        result[index] = (loss(c, above) - loss(c, below)) / (2. * h)
    return result


def oracle(c):
    y, gradient = edge_forward(c, c.features), edge_pullback(c, c.seed)
    exact(y - c.target, c.seed)
    updated = c.features - RATE * gradient
    updated_y = edge_forward(c, updated)
    matrix = csr_array((c.data.copy(), c.indices.copy(), c.indptr.copy()),
                       shape=(c.targets, c.sources), copy=True)
    stored = int(c.indptr[-1])
    exact(matrix.data, c.data[:stored])
    np.testing.assert_array_equal(matrix.indices, c.indices[:stored])
    np.testing.assert_array_equal(matrix.indptr, c.indptr)
    scipy_inputs = (matrix.data, matrix.indices, matrix.indptr, c.features, c.seed, c.target)
    before = snapshot(scipy_inputs)
    scipy_y, scipy_gradient = matrix @ c.features, matrix.T @ c.seed
    exact(scipy_y, y)
    exact(scipy_gradient, gradient)
    exact(matrix @ (c.features - RATE * scipy_gradient), updated_y)
    assert snapshot(scipy_inputs) == before, c.name
    for result in (scipy_y, scipy_gradient):
        assert not any(np.shares_memory(result, a) for a in scipy_inputs), c.name
    # Independent grouping of literal edges by source checks the entire owned
    # transpose layout (not just its product). Never form a dense adjacency.
    stored_edges = tuple(edge for row in range(c.targets) for edge in c.edges if edge[0] == row)
    transposed = packed(tuple((s, t, w) for t, s, w in stored_edges), c.sources)
    return y, gradient, updated, updated_y, transposed


def check_runner(runner, fixtures, expected, differences):
    result = subprocess.run([str(runner.resolve())], input="\n".join(map(record, fixtures)) + "\n",
                            text=True, capture_output=True, check=True, timeout=60)
    lines = result.stdout.splitlines()
    assert len(lines) == len(fixtures), (runner.name, result.stdout, result.stderr)
    training = {"loss_decreased": 0, "zero_gradient_unchanged": 0}
    outputs = {}
    for c, line in zip(fixtures, lines, strict=True):
        fields = line.split("|")
        status = Status(fields[0])
        if c.error:
            assert status is Status.ERROR and c.error in "|".join(fields[1:]), (c.name, line)
            continue
        assert status is Status.OK and len(fields) == 11, (c.name, line)
        assert tuple(map(int, fields[1:4])) == (c.targets, c.sources, c.channels), c.name
        y = decoded(fields[4], (c.targets, c.channels))
        gradient = decoded(fields[5], (c.sources, c.channels))
        updated = decoded(fields[6], c.features.shape)
        updated_y = decoded(fields[7], y.shape)
        ey, eg, eu, euy, (td, ti, tp) = expected[c.name]
        for actual, reference in ((y, ey), (gradient, eg), (updated, eu), (updated_y, euy)):
            exact(actual, reference)
        exact(decoded(fields[8], td.shape), td)
        np.testing.assert_array_equal(np.array(fields[9].split(), dtype=np.int64), ti)
        np.testing.assert_array_equal(np.array(fields[10].split(), dtype=np.int64), tp)
        # Adjoint identity is checked using BOTH native outputs, not two oracles.
        lhs, rhs = float(np.sum(y * c.seed)), float(np.sum(c.features * gradient))
        assert lhs == rhs, (c.name, lhs, rhs)
        if c.name in differences:
            np.testing.assert_array_equal(gradient, differences[c.name])
        before = float(np.sum((y - c.target) ** 2) / 2.)
        after = float(np.sum((updated_y - c.target) ** 2) / 2.)
        if np.any(gradient):
            assert after < before, (c.name, before, after)
            training["loss_decreased"] += 1
        else:
            exact(updated, c.features)
            assert after == before, c.name
            training["zero_gradient_unchanged"] += 1
        outputs[c.name] = (y, gradient, before, after)

    base, wrong = outputs[SQUARE_CASE], outputs[FORWARD_SEED_CASE][0]
    mismatch = int(np.count_nonzero(base[1] != wrong))
    wrong_rhs = float(np.sum(forward.FEATURES * wrong))
    lhs = float(np.sum(base[0] * SEED))
    assert mismatch > 0 and wrong_rhs != lhs, "wrong-orientation control failed to discriminate"
    exact(outputs[EMPTY_TARGET_SEEDS_CASE][1], base[1])
    exact(outputs[ISOLATED_SOURCE_FEATURES_CASE][0], base[0])
    valid = [c for c in fixtures if c.error is None]
    return {
        "runner": runner.name, "outcome": "PASS", "valid_cases": len(valid),
        "rejected_shapes_or_descriptors": len(fixtures) - len(valid),
        "adjoint_identities": len(valid), "owned_transpose_and_native_ownership_checks": len(valid),
        "exact_forward_values": sum(c.targets * c.channels for c in valid),
        "exact_pullback_values": sum(c.sources * c.channels for c in valid),
        "finite_difference_coordinates": sum(a.size for a in differences.values()),
        "training_steps": training,
        "square_training_loss": {"before": base[2], "after": base[3]},
        "wrong_orientation": {"mismatched_values": mismatch, "correct_inner_product": lhs,
                              "wrong_inner_product": wrong_rhs},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runners", nargs="+", type=Path)
    args = parser.parse_args()
    if (np.__version__, scipy.__version__) != (forward.NUMPY_VERSION, forward.SCIPY_VERSION):
        raise SystemExit(f"Use NumPy {forward.NUMPY_VERSION} / SciPy {forward.SCIPY_VERSION}")
    fixtures = list(cases())
    assert len({c.name for c in fixtures}) == len(fixtures)
    before = [snapshot(arrays(c)) for c in fixtures]
    expected = {c.name: oracle(c) for c in fixtures if c.error is None}
    differences = {c.name: finite_difference(c) for c in fixtures if c.name in FINITE_DIFFERENCE_CASES}
    runs = [check_runner(runner, fixtures, expected, differences) for runner in args.runners]
    assert [snapshot(arrays(c)) for c in fixtures] == before, "Python fixtures changed"
    paths = [TRIAL / "pullback.mojo", Path(__file__).resolve(), TRIAL.parent / "sparse-features" / "aggregate.mojo",
             TRIAL.parent / "sparse-features" / "check.py", ROOT / "src/mojj/sparse_csr.mojo"]
    print(json.dumps({
        "captured_at_utc": datetime.now(timezone.utc).isoformat(),
        "python": platform.python_version(), "numpy": np.__version__, "scipy": scipy.__version__,
        "platform": platform.system(), "machine": platform.machine(), "learning_rate": RATE,
        "runs": runs, "valid_cases": [c.name for c in fixtures if c.error is None],
        "rejected_cases": [c.name for c in fixtures if c.error is not None],
        "sha256": {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in paths},
    }, indent=2))


if __name__ == "__main__":
    main()
