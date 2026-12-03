"""Bounded scalar-dx differential, pinned to NumPy 2.5.5 / SciPy 1.18.0.

Freeze the reference before changing the evaluator:
  ORACLE_PYTHON dx_holdout.py --freeze /tmp/trapezoid-dx-reference.json.gz
Then pass label=binary arguments for the differential driver. No builds/network.
All non-NaN outputs (including infinity and signed zero) must match bits;
NaNs match classification only. Shape and error outcomes must also match.
"""

import argparse
from collections import Counter
from fractions import Fraction
import gzip
import hashlib
import json
import math
from pathlib import Path
import subprocess
import warnings

import numpy as np
import scipy
from scipy.integrate import trapezoid

from holdout import bits, same


NUMPY_VERSION = "2.5.5"
SCIPY_VERSION = "1.18.0"
SPACINGS = [None, 1., -1., 2.5, -0.125, 0., -0.,
            np.nextafter(0., 1.), -np.nextafter(0., 1.),
            np.finfo(float).tiny, -np.finfo(float).tiny,
            1e-200, 1e200, np.finfo(float).max, -np.finfo(float).max,
            np.inf, -np.inf, np.nan]


def comparison_controls():
    """Independent controls pin the equality policy, including zero signs."""
    assert same(np.array([np.nan]), np.array([0xFFF8000000000001], dtype=np.uint64).view(float))
    for left, right in [(0., -0.), (np.inf, -np.inf), (np.inf, np.nan),
                        (0., np.nextafter(0., 1.)), (1., np.nextafter(1., 2.))]:
        assert not same(np.array([left]), np.array([right]))
    assert same(np.array([0., -0., np.inf, -np.inf]), np.array([0., -0., np.inf, -np.inf]))


def small_cases():
    """Frozen, cheap cases suitable for offline fixtures too."""
    huge, tiny = np.finfo(float).max, np.nextafter(0., 1.)
    patterns = [[], [np.nan], [np.inf], [-0.], [-0., -0.], [1., 3., -2., 4.],
                [tiny, tiny], [tiny, 2*tiny, -tiny, 11*tiny],
                [huge, huge], [huge, -huge, -huge, huge],
                [huge, huge, 0., -huge, -huge], [np.inf, -np.inf],
                [1., np.inf, -1.], [np.nan, 1.],
                [1e16, 1., -1e16, 1., 3., -2., .125],
                [2.**54, 0., 2., 0., -2.**54, 0., 2., 0.],
                [1. + 2.**-52, 1. - 2.**-43, -1.001, -.999, 1.01, 1./1.01]]
    for pattern in patterns:
        a = np.asarray(pattern, dtype=float)
        for dx in SPACINGS:
            for y, axis in [(a, None), (np.repeat(a[:, None], 3, axis=1), 0),
                            (np.repeat(a[None, :], 3, axis=0), -1)]:
                yield y, axis, dx, "special"
    for shape in [(), (0,), (1,), (2,), (2, 0, 3), (2, 1, 3), (2, 4, 3),
                  (2, 1, 5, 3, 2), (1,)*62 + (2, 4), (4,) + (1,)*62 + (2,)]:
        y = np.arange(math.prod(shape), dtype=float).reshape(shape)
        for axis in dict.fromkeys([None, -len(shape)-1, -len(shape), -1, 0,
                                  len(shape)//2, len(shape)-1, len(shape), -(1<<63), (1<<63)-1]):
            for dx in [None, 1., -2., -0., np.nan, np.inf]:
                yield y, axis, dx, "shape"


def cases():
    yield from small_cases()
    rng = np.random.default_rng(0xD07A4F2026)
    for n in [7, 8, 9, 127, 128, 129, 257, 1025, 8193, 24001]:
        for axis in [0, 1, 2]:
            shape = [2, 3, 2]
            shape[axis] = n
            ordinary = rng.standard_normal(shape)
            cancel = np.ones(shape)
            sl = [slice(None)] * 3
            sl[axis] = 0
            cancel[tuple(sl)] = 2e16
            sl[axis] = -1
            cancel[tuple(sl)] = -2e16
            for dx in [None, 1., -2.5, .1, np.nextafter(0., 1.), 1e200]:
                yield ordinary, axis, dx, "random"
                yield cancel, axis-len(shape), dx, "cancellation"
    for _ in range(90):
        shape = tuple(map(int, rng.integers(1, 7, size=int(rng.integers(1, 6)))))
        y = rng.standard_normal(shape) * 10.**int(rng.integers(-200, 201))
        dx = SPACINGS[int(rng.integers(len(SPACINGS)))]
        yield y, int(rng.integers(-len(shape), len(shape))), dx, "random"
    for _ in range(90):
        y = rng.integers(0, 2**64, size=(3, 11, 2), dtype=np.uint64).view(np.float64)
        dx = rng.integers(0, 2**64, size=1, dtype=np.uint64).view(np.float64)[0]
        yield y, int(rng.integers(-3, 3)), dx, "raw_bits"


def reference(y, axis, dx):
    options = dict(axis=-1 if axis is None else axis)
    if dx is not None:
        options["dx"] = dx
    errors, answers = [], []
    for kernel in [np.trapezoid, trapezoid]:
        try:
            answers.append(np.asarray(kernel(y, **options)))
            errors.append(False)
        except (IndexError, ValueError, OverflowError):
            errors.append(True)
    assert errors[0] == errors[1], (y.shape, axis, dx, errors)
    if errors[0]:
        return None
    assert answers[0].shape == answers[1].shape and same(*answers), (y.shape, axis, dx, answers)
    return answers[0]


def panel_budget(y, axis, dx, ref, stats):
    """Only reduction error: exact sum of already-rounded, dx-scaled panels."""
    axis = -1 if axis is None else axis
    dx = 1. if dx is None else dx
    left = [slice(None)] * y.ndim
    right = left.copy()
    left[axis], right[axis] = slice(1, None), slice(None, -1)
    panels = np.moveaxis(dx * (y[tuple(left)] + y[tuple(right)]) / 2., axis, -1)
    n = panels.shape[-1]
    if n > 1025:
        return 0.
    maximum = 0.
    for lane, result in zip(panels.reshape(ref.size, n), ref.ravel(), strict=True):
        if not np.isfinite(lane).all() or not math.isfinite(float(result)):
            continue
        try:
            magnitude = math.fsum(abs(float(p)) for p in lane)
        except OverflowError:
            continue
        exact = sum((Fraction(float(p)) for p in lane), Fraction())
        eps = float(np.finfo(float).eps)
        budget = 4 * (n*eps/(1-n*eps)) * magnitude + 2*n*math.ulp(0.)
        error = float(abs(Fraction(float(result)) - exact))
        assert error <= budget, (y.shape, axis, dx, error, budget)
        stats["finite_panel_budget_checks"] += 1
        maximum = max(maximum, error/budget if budget else 0.)
    return maximum


def freeze():
    assert np.__version__ == NUMPY_VERSION and scipy.__version__ == SCIPY_VERSION
    comparison_controls()
    rows, expected, encoded = [], [], []
    stats = Counter()
    maximum = 0.
    with warnings.catch_warnings(), np.errstate(all="ignore"):
        warnings.simplefilter("ignore", RuntimeWarning)
        for y, axis, dx, kind in cases():
            row = "|".join([" ".join(map(str, y.shape)), bits(y),
                            "*" if axis is None else str(axis),
                            "*" if dx is None else bits(dx)])
            rows.append(row)
            ref = reference(y, axis, dx)
            expected.append(ref)
            stats["cases"] += 1
            stats["kind_" + kind] += 1
            if ref is None:
                stats["expected_errors"] += 1
                encoded.append(None)
                continue
            stats["valid_cases"] += 1
            stats["outputs_per_kernel"] += ref.size
            stats["nan_outputs_per_kernel"] += int(np.isnan(ref).sum())
            stats["infinite_outputs_per_kernel"] += int(np.isinf(ref).sum())
            stats["positive_zero_outputs_per_kernel"] += int(((ref == 0) & ~np.signbit(ref)).sum())
            stats["negative_zero_outputs_per_kernel"] += int(((ref == 0) & np.signbit(ref)).sum())
            encoded.append(dict(shape=list(ref.shape), bits=bits(ref)))
            maximum = max(maximum, panel_budget(y, axis, dx, ref, stats))
    payload = "\n".join(rows) + "\n"
    document = dict(numpy=np.__version__, scipy=scipy.__version__, seed="0xD07A4F2026",
                    comparison="finite, zero and infinity bits exact; NaNs by classification; shapes and errors exact",
                    panel_order="dx * (right + left) / 2; reduce separately rounded panels",
                    corpus_sha256=hashlib.sha256(payload.encode()).hexdigest(),
                    stats=dict(stats), max_panel_sum_budget_ratio=maximum,
                    panel_sum_budget="4*gamma_n*sum(abs(rounded_panels)) + 2*n*min_subnormal",
                    rows=rows, expected=encoded)
    return payload, expected, document


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--freeze", type=Path)
    parser.add_argument("binaries", nargs="*")
    args = parser.parse_args()
    payload, expected, document = freeze()
    if args.freeze:
        with gzip.open(args.freeze, "wt") as stream:
            json.dump(document, stream, allow_nan=False)
    reports = []
    for arg in args.binaries:
        label, binary = arg.split("=", 1)
        done = subprocess.run([binary], input=payload, text=True, capture_output=True, check=True, timeout=90)
        answers = done.stdout.splitlines()
        assert len(answers) == len(expected), (label, len(answers), len(expected), done.stderr[:2000])
        counts = Counter()
        for i, (line, ref) in enumerate(zip(answers, expected, strict=True)):
            if ref is None:
                assert line == "error", (label, i, line)
                counts["errors"] += 1
                continue
            fields = line.split("|")
            assert len(fields) == 4, (label, i, line)
            for offset in [0, 2]:
                shape = tuple(map(int, fields[offset].split()))
                actual = np.asarray([int(v) for v in fields[offset+1].split()], dtype=np.int64).view(np.float64)
                assert shape == ref.shape and actual.size == ref.size and same(actual, ref.ravel()), (label, i, document["rows"][i][:100], line, ref)
                counts["kernel_outputs"] += actual.size
                counts["kernel_calls"] += 1
        reports.append(dict(label=label, binary=binary, **counts))
    assert args.freeze or reports, "pass --freeze or at least one label=binary"
    print(json.dumps({k: v for k, v in document.items() if k not in ["rows", "expected"]}
                     | dict(reference_bit_differences=0, reports=reports), indent=2))


if __name__ == "__main__":
    main()
