"""Pinned differential for prebuilt trapezoid drivers; no network or builds.

Run under NumPy 2.5.5 and SciPy 1.18.0, passing label=binary arguments.
Finite outputs and zero signs must match bits; NaNs must match class.
The existing sum budget, 4*gamma_n*sum(abs(panels)) + 2*n*min_subnormal,
is also recorded against an exact sum of individually rounded panels.
"""

from collections import Counter
from fractions import Fraction
import json
import math
import subprocess
import sys
import warnings

import numpy as np
import scipy
from scipy.integrate import trapezoid


def cases():
    rng = np.random.default_rng(0x7A4F2026)
    huge = np.finfo(float).max
    tiny = np.nextafter(0., 1.)
    for shape in [(), (0,), (1,), (2,), (2, 0, 3), (2, 1, 3), (2, 4, 3),
                  (2, 1, 5, 3, 2), (1,)*62 + (2, 4), (4,) + (1,)*62 + (2,)]:
        y = np.arange(math.prod(shape), dtype=float).reshape(shape)
        for axis in dict.fromkeys([None, -len(shape)-1, -len(shape), -1, 0,
                                  len(shape)//2, len(shape)-1, len(shape), -(1<<63), (1<<63)-1]):
            yield y, axis, "shape"
    patterns = [[], [np.nan], [np.inf], [-0.], [-0., -0.],
                [tiny, tiny], [tiny, 2*tiny, -tiny, 11*tiny],
                [huge, huge], [huge, -huge, -huge, huge],
                [huge, huge, 0., -huge, -huge],
                [np.inf, -np.inf], [np.nan, 1.], [1., np.inf, -1.],
                [1e16, 1., -1e16, 1., 3., -2., .125],
                [2.**54, 0., 2., 0., -2.**54, 0., 2., 0.]]
    for p in patterns:
        a = np.asarray(p, dtype=float)
        for y, axis in [(a, None), (np.repeat(a[:, None], 3, axis=1), 0),
                        (np.repeat(a[None, :], 3, axis=0), 1)]:
            yield y, axis, "extreme"
    for n in [7, 8, 9, 127, 128, 129, 257, 1025, 8193, 24001, 100001]:
        for axis in [0, 1, 2]:
            shape = [2, 3, 2]
            shape[axis] = n
            yield rng.standard_normal(shape), axis, "random"
            y = np.ones(shape)
            sl = [slice(None)] * 3
            sl[axis] = 0
            y[tuple(sl)] = 2e16
            sl[axis] = -1
            y[tuple(sl)] = -2e16
            yield y, axis-len(shape), "cancellation"
    for _ in range(60):
        shape = tuple(map(int, rng.integers(1, 7, size=int(rng.integers(1, 7)))))
        y = rng.standard_normal(shape) * 10.**int(rng.integers(-200, 201))
        yield y, int(rng.integers(-len(shape), len(shape))), "random"
    for _ in range(60):
        y = rng.integers(0, 2**64, size=(3, 11, 2), dtype=np.uint64).view(np.float64)
        yield y, int(rng.integers(-3, 3)), "raw_bits"


def same(actual, expected):
    return np.all((np.isnan(actual) & np.isnan(expected)) | (actual.view(np.int64) == expected.view(np.int64)))


def bits(y):
    return " ".join(map(str, np.asarray(y).ravel().view(np.int64)))


def rounded_panels(y, axis):
    left = [slice(None)] * y.ndim
    right = left.copy()
    left[axis] = slice(1, None)
    right[axis] = slice(None, -1)
    return (y[tuple(left)] + y[tuple(right)]) / 2.


def main():
    assert np.__version__ == "2.5.5" and scipy.__version__ == "1.18.0"
    tiny = math.ulp(0.0)
    rows, expected = [], []
    stats = Counter()
    max_bound_ratio = 0.
    max_ideal_abs_error = 0.
    max_ideal_relative_error = 0.
    max_ideal_bound_ratio = 0.
    worst_absolute = None
    worst_relative = None
    with warnings.catch_warnings(), np.errstate(all="ignore"):
        warnings.simplefilter("ignore", RuntimeWarning)
        for y, axis, kind in cases():
            stats["cases"] += 1
            stats["kind_" + kind] += 1
            rows.append("|".join([" ".join(map(str, y.shape)), bits(y), "*" if axis is None else str(axis)]))
            try:
                ref = np.asarray(np.trapezoid(y, axis=-1 if axis is None else axis))
                other = np.asarray(trapezoid(y, axis=-1 if axis is None else axis))
            except (IndexError, ValueError, OverflowError):
                expected.append(None)
                stats["expected_errors"] += 1
                continue
            assert ref.shape == other.shape and same(ref, other), (y.shape, axis, ref, other)
            expected.append(ref)
            stats["valid_cases"] += 1
            stats["outputs_per_kernel"] += ref.size
            selected = -1 if axis is None else axis
            panels = np.moveaxis(rounded_panels(y, selected), selected, -1)
            n = panels.shape[-1]
            # Exact rational checks stay bounded; long axes still require bit equality.
            if n > 1025:
                continue
            for p, result in zip(panels.reshape((ref.size, n)), ref.ravel(), strict=True):
                if not np.isfinite(p).all():
                    stats["lanes_with_nonfinite_panels"] += 1
                    continue
                exact_panels = sum(map(Fraction, map(float, p)), Fraction())
                try:
                    truth = float(exact_panels)
                except OverflowError:
                    continue
                if not math.isfinite(float(result)):
                    stats["finite_panels_reduction_overflow"] += 1
                    continue
                try:
                    magnitude = math.fsum(abs(float(v)) for v in p)
                except OverflowError:
                    stats["panel_magnitude_overflow"] += 1
                    continue
                eps = float(np.finfo(float).eps)
                gamma = n * eps / (1. - n * eps)
                budget = 4. * gamma * magnitude + 2*n*tiny
                error = float(abs(Fraction(float(result)) - exact_panels))
                assert error <= budget, (y.shape, axis, error, budget)
                max_bound_ratio = max(max_bound_ratio, error / budget if budget else 0.)
                stats["finite_panel_budget_checks"] += 1
            lanes = np.moveaxis(y, selected, -1)
            m = lanes.shape[-1]
            for lane, result in zip(lanes.reshape((ref.size, m)), ref.ravel(), strict=True):
                if not np.isfinite(lane).all() or not math.isfinite(float(result)):
                    continue
                ideal = sum(((Fraction(float(lane[i+1])) + Fraction(float(lane[i]))) / 2
                             for i in range(max(0, m-1))), Fraction())
                try:
                    ideal_float = float(ideal)
                except OverflowError:
                    continue
                if math.isfinite(ideal_float):
                    error = float(abs(Fraction(float(result)) - ideal))
                    example = dict(shape=list(y.shape), axis=axis, kind=kind,
                                   sample_bits=bits(lane), reference=float(result),
                                   exact_integral_rounded=ideal_float, absolute_error=error)
                    if error > max_ideal_abs_error:
                        worst_absolute = example
                    max_ideal_abs_error = max(max_ideal_abs_error, error)
                    if ideal_float:
                        relative_error = error/abs(ideal_float)
                        if relative_error > max_ideal_relative_error:
                            worst_relative = dict(example, relative_error=relative_error)
                        max_ideal_relative_error = max(max_ideal_relative_error, relative_error)
                    stats["ideal_error_checks"] += 1
                    try:
                        sample_magnitude = math.fsum(abs(float(v)) for v in lane)
                    except OverflowError:
                        stats["sample_magnitude_overflow"] += 1
                        continue
                    gamma = m * float(np.finfo(float).eps) / (1. - m * float(np.finfo(float).eps))
                    budget = 4. * gamma * sample_magnitude + 2*m*tiny
                    assert error <= budget, (y.shape, axis, error, budget)
                    max_ideal_bound_ratio = max(max_ideal_bound_ratio, error/budget if budget else 0.)
                    stats["finite_sample_budget_checks"] += 1
    payload = "\n".join(rows) + "\n"
    reports = []
    for arg in sys.argv[1:]:
        label, binary = arg.split("=", 1)
        done = subprocess.run([binary], input=payload, text=True, capture_output=True, check=True)
        answers = done.stdout.splitlines()
        assert len(answers) == len(expected), (label, len(answers), len(expected), done.stderr)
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
                assert shape == ref.shape and same(actual, ref.ravel()), (label, i, rows[i][:100], line, ref)
                counts["kernel_outputs"] += actual.size
                counts["kernel_calls"] += 1
        reports.append(dict(label=label, binary=binary, **counts))
    assert reports, "pass at least one label=binary argument"
    print(json.dumps(dict(numpy=np.__version__, scipy=scipy.__version__, stats=dict(stats),
                         finite_panel_budget="4*gamma_n*sum(abs(rounded_panels)) + 2*n*min_subnormal",
                         max_panel_sum_budget_ratio=max_bound_ratio,
                         max_exact_sample_budget_ratio=max_ideal_bound_ratio,
                         max_abs_error_vs_exact_sample_trapezoid=max_ideal_abs_error,
                         max_relative_error_vs_exact_sample_trapezoid=max_ideal_relative_error,
                         worst_absolute_error=worst_absolute, worst_relative_error=worst_relative,
                         error_targets="exact rational values before target rounding",
                         reference_bit_differences=0, reports=reports), indent=2))


if __name__ == "__main__":
    main()
