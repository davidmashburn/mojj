"""Pinned shared-coordinate trapezoid differential; no network or builds.

Freeze before editing the evaluator with --freeze PATH; later use --reference
PATH label=binary ... to consume those exact frozen gates (not recomputed ones).
--fixtures PATH writes a compact offline Mojo replay from the small cases.
All supported inputs have owned C-order Float64 y and one Float64 x vector
whose length equals the selected y extent. Upstream's other broadcasting is
intentionally excluded and tested as rejection in the handwritten replay.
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

VERSIONS = ("2.5.5", "1.18.0")
SEED = 0xC004D2026


def bits(a):
    return " ".join(map(str, np.asarray(a, dtype=np.float64).ravel().view(np.int64)))


def same(a, b):
    return bool(np.all((a.view(np.uint64) == b.view(np.uint64)) | (np.isnan(a) & np.isnan(b))))


def small_cases():
    huge, tiny = np.finfo(float).max, np.nextafter(0., 1.)
    for shape in [(0,), (1,), (2, 0, 3), (2, 1, 3), (0, 4, 3), (2, 3, 0),
                  (2, 4, 3), (2, 1, 5, 3, 2), (1,)*62+(2, 4), (4,)+(1,)*62+(2,)]:
        y = np.arange(math.prod(shape), dtype=float).reshape(shape)
        for axis in dict.fromkeys([0, -1, len(shape)//2, -len(shape)]):
            n = shape[axis]
            x = np.arange(n, dtype=float)[::-1].copy()
            if n == 1:
                x[0] = np.nan
            yield y, axis, x, "shape"
    patterns = [[], [np.nan], [np.inf], [-0.], [-0., -0.],
                [tiny, tiny], [tiny, 2*tiny, -tiny, 11*tiny],
                [huge, huge], [huge, -huge, -huge, huge], [huge, huge, 0., -huge, -huge],
                [np.inf, -np.inf], [np.nan, 1.], [1., np.inf, -1.], [1., 3., -2., 4.],
                [1e16, 1., -1e16, 1., 3., -2., .125],
                [2.**54, 0., 2., 0., -2.**54, 0., 2., 0.]]
    for p in patterns:
        a = np.asarray(p, dtype=float)
        n = len(a)
        coords = [np.arange(n, dtype=float), -np.arange(n, dtype=float),
                  np.zeros(n), np.full(n, -0.), np.full(n, np.inf), np.full(n, np.nan),
                  np.arange(n, dtype=float)*tiny,
                  np.resize(np.array([-huge, huge]), n),
                  np.resize(np.array([0., 2., 2., -1.]), n),
                  np.resize(np.array([0., np.nextafter(1., 2.), -1., 1.+2.**-51]), n)]
        for x in coords:
            for y, axis in [(a, -1), (np.repeat(a[:, None], 3, axis=1), 0),
                            (np.repeat(a[None, :], 2, axis=0), 1)]:
                yield y, axis, x, "special"
    # Separately expose delta overflow, adjacent overflow, product overflow,
    # halving/subnormal order, nonmonotonic coordinates and repeated infinities.
    for y, x in [([tiny, tiny], [0., 1.]), ([1., 1.], [-huge, huge]),
                 ([huge, huge], [0., 0.]), ([1., 1.], [0., huge]),
                 ([1., -1.], [-huge, huge]), ([tiny, tiny], [0., .5]),
                 ([1., 3., -2., 4.], [0., 2., 2., -1.])]:
        yield np.array(y), -1, np.array(x), "order_control"


def cases():
    yield from small_cases()
    rng = np.random.default_rng(SEED)
    for n in [7, 8, 9, 127, 128, 129, 257, 1025, 8193]:
        for axis in range(3):
            shape = [2, 3, 2]
            shape[axis] = n
            for kind in ["random", "cancellation"]:
                y = rng.standard_normal(shape) if kind == "random" else np.ones(shape)
                if kind == "cancellation":
                    sl = [slice(None)]*3
                    sl[axis] = 0
                    y[tuple(sl)] = 2e16
                    sl[axis] = -1
                    y[tuple(sl)] = -2e16
                for x in [rng.standard_normal(n), np.arange(n, dtype=float)*-.125]:
                    yield y, axis-3, x, kind
    for kind in ["random_finite", "raw_bits"]:
        for _ in range(72):
            shape = tuple(map(int, rng.integers(1, 6, size=int(rng.integers(1, 5)))))
            axis = int(rng.integers(-len(shape), len(shape)))
            if kind == "random_finite":
                y = rng.standard_normal(shape)*10.**int(rng.integers(-150, 151))
                x = rng.standard_normal(shape[axis])*10.**int(rng.integers(-150, 151))
            else:
                y = rng.integers(0, 2**64, size=shape, dtype=np.uint64).view(float)
                x = rng.integers(0, 2**64, size=shape[axis], dtype=np.uint64).view(float)
            yield y, axis, x, kind


def reference(y, axis, x):
    assert x.ndim == 1 and len(x) == y.shape[axis]
    answers = [np.asarray(kernel(y, x=x, axis=axis)) for kernel in (np.trapezoid, trapezoid)]
    assert answers[0].shape == answers[1].shape and same(*answers)
    return answers[0]


def panel_budget(y, axis, x, ref, stats):
    samples = np.moveaxis(y, axis, -1)
    panels = np.diff(x)*(samples[..., 1:]+samples[..., :-1])/2.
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
        budget = 4*(n*eps/(1-n*eps))*magnitude + 2*n*math.ulp(0.)
        error = float(abs(Fraction(float(result))-exact))
        assert error <= budget, (y.shape, axis, x, error, budget)
        stats["finite_panel_budget_checks"] += 1
        maximum = max(maximum, error/budget if budget else 0.)
    return maximum


def freeze():
    assert (np.__version__, scipy.__version__) == VERSIONS
    # Equality policy controls detect accidental tolerance/zero-sign relaxation.
    assert same(np.array([np.nan]), np.array([-np.nan]))
    assert not same(np.array([0.]), np.array([-0.]))
    assert not same(np.array([1.]), np.array([np.nextafter(1., 2.)]))
    rows, expected, stats = [], [], Counter()
    maximum = 0.
    with warnings.catch_warnings(), np.errstate(all="ignore"):
        warnings.simplefilter("ignore", RuntimeWarning)
        for y, axis, x, kind in cases():
            ref = reference(y, axis, x)
            rows.append("|".join([" ".join(map(str, y.shape)), bits(y), str(axis), "x", bits(x)]))
            expected.append(dict(shape=list(ref.shape), bits=bits(ref)))
            stats["cases"] += 1
            stats["kind_"+kind] += 1
            stats["outputs_per_kernel"] += ref.size
            stats["nan_outputs_per_kernel"] += int(np.isnan(ref).sum())
            stats["infinite_outputs_per_kernel"] += int(np.isinf(ref).sum())
            stats["positive_zero_outputs_per_kernel"] += int(((ref == 0) & ~np.signbit(ref)).sum())
            stats["negative_zero_outputs_per_kernel"] += int(((ref == 0) & np.signbit(ref)).sum())
            maximum = max(maximum, panel_budget(y, axis, x, ref, stats))
    payload = "\n".join(rows)+"\n"
    return dict(numpy=np.__version__, scipy=scipy.__version__, seed=hex(SEED),
                comparison="finite/zero/infinity bits exact, NaNs by classification; shapes exact",
                panel_order="diff(x) * (right + left) / 2, separately rounded panels",
                panel_sum_budget="4*gamma_n*sum(abs(rounded_panels)) + 2*n*min_subnormal",
                max_panel_sum_budget_ratio=maximum, stats=dict(stats),
                corpus_sha256=hashlib.sha256(payload.encode()).hexdigest(), rows=rows, expected=expected)


def fixtures(path):
    def mojo_bits(a):
        return "["+", ".join(f"0x{int(b):016x}" for b in np.asarray(a, dtype=float).ravel().view(np.uint64))+"]"
    lines = ['"""Generated by coordinates_holdout.py; NumPy 2.5.5 / SciPy 1.18.0."""',
             '', 'import mojj as jj', 'from _checks import check, noun', '', '', '@no_inline',
             'def fixture(data: List[UInt64], dims: List[Int], axis: Int, coordinates: List[UInt64],',
             '            output: List[UInt64], output_dims: List[Int]) raises:',
             '    var y = noun(data, dims)', '    var x = noun(coordinates, [len(coordinates)])',
             '    var expected = noun(output, output_dims)',
             '    var bounds = List[Float64](length=len(output), fill=0.)',
             '    check("numpy_trapezoid x", jj.numpy_trapezoid(y, axis, x=x), expected, bounds)',
             '    check("scipy_integrate_trapezoid x", jj.scipy_integrate_trapezoid(y, axis, x=x), expected, bounds)',
             '', '', 'def reference_coordinate_cases() raises:']
    count = 0
    with warnings.catch_warnings(), np.errstate(all="ignore"):
        warnings.simplefilter("ignore", RuntimeWarning)
        for i, (y, axis, x, kind) in enumerate(small_cases()):
            # Rotate vector/strided/contiguous layout, retaining all patterns/x.
            if kind == "special" and i % 3 != (i // 3) % 3:
                continue
            ref = reference(y, axis, x)
            lines.append(f"    fixture({mojo_bits(y)}, {list(y.shape)}, {axis}, {mojo_bits(x)}, {mojo_bits(ref)}, {list(ref.shape)})")
            count += 1
    path.write_text("\n".join(lines)+"\n")
    return count


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--freeze", type=Path)
    p.add_argument("--reference", type=Path)
    p.add_argument("--fixtures", type=Path)
    p.add_argument("binaries", nargs="*")
    args = p.parse_args()
    if args.reference:
        with gzip.open(args.reference, "rt") as f:
            doc = json.load(f)
    else:
        doc = freeze()
    payload = "\n".join(doc["rows"])+"\n"
    assert hashlib.sha256(payload.encode()).hexdigest() == doc["corpus_sha256"]
    if args.freeze:
        with gzip.open(args.freeze, "wt") as f:
            json.dump(doc, f, allow_nan=False)
    summary = {k:v for k,v in doc.items() if k not in ("rows", "expected")}
    if args.fixtures:
        summary["offline_fixture_count"] = fixtures(args.fixtures)
    reports = []
    for arg in args.binaries:
        label, binary = arg.split("=", 1)
        run = subprocess.run([binary], input=payload, text=True, capture_output=True, check=True, timeout=60)
        answers = run.stdout.splitlines()
        assert len(answers) == len(doc["expected"]), (label, len(answers), run.stderr[:1000])
        count = 0
        for i, (line, ref) in enumerate(zip(answers, doc["expected"], strict=True)):
            fields = line.split("|")
            assert len(fields) == 4, (label, i, line)
            expected = np.array([int(v) for v in ref["bits"].split()], dtype=np.int64).view(float)
            for offset in (0, 2):
                shape = list(map(int, fields[offset].split()))
                actual = np.array([int(v) for v in fields[offset+1].split()], dtype=np.int64).view(float)
                assert shape == ref["shape"] and actual.size == expected.size and same(actual, expected), (label, i, doc["rows"][i][:140], line, ref)
                count += actual.size
        reports.append(dict(label=label, cases=len(answers), kernel_calls=2*len(answers), kernel_outputs=count, reference_bit_differences=0))
    summary["reports"] = reports
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
