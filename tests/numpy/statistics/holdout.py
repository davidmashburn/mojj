"""Compare separately built Mojo runners to the NumPy 2.5.5 oracle.

From the repository root:
    pixi run mojo build -I src -I tests/numpy tests/numpy/statistics/differential.mojo -o /tmp/mojj-stat
    pixi run mojo build --fp-mode contract=off -I src -I tests/numpy tests/numpy/statistics/differential.mojo -o /tmp/mojj-stat-strict
    python tests/numpy/statistics/holdout.py /tmp/mojj-stat /tmp/mojj-stat-strict
"""
import subprocess
import sys
import warnings

import numpy as np

assert np.__version__ == "2.5.5"
rng = np.random.default_rng(38194012)
shapes = [(), (0,), (1,), (4,), (7,), (8,), (9,), (33,), (127,), (128,), (129,),
          (513,), (8193,), (9977,), (32771,), (1, 257, 1), (3, 129), (129, 3),
          (1, 0, 2), (2, 4, 7), (3, 257, 2), (257, 1, 3, 1)]
for j in range(48):
    shapes.append(tuple(map(int, rng.integers(0, 8, size=int(rng.integers(1, 5))))))
cases = []
for j, shape in enumerate(shapes):
    size = int(np.prod(shape, dtype=int))
    psize = min(size, 193)
    # Vary round-off, cancellation, under/overflow and NaN propagation independently.
    finite = rng.normal(size=psize)
    near = 2.**48 + rng.integers(-9, 10, size=psize)*2.**-4
    small = np.ldexp(finite, rng.integers(-540, -525, size=psize))
    raw = rng.bit_generator.random_raw(psize).view(np.float64)
    if psize >= 3:
        raw[:3] = np.array([1, 0xfff0000000000000, 0xfff0000000000001], dtype=np.uint64).view(np.float64)
    for k, pattern in enumerate((finite, near, small, raw)):
        a = np.resize(pattern, shape)
        axes = [None] + [i if (k+j)%2 else i-len(shape) for i in range(len(shape))]
        for axis in axes:
            count = size if axis is None else shape[axis]
            for d in (0, (-3, count, count+2, -2**63, 1, -2**63+count, 2**63-1)[(k+j)%7]):
                keep = bool((j+k+d)%2)
                cases.append((pattern, a, axis, d, keep))

def encoded(items):
    return " ".join(map(str, items))

def matches(actual, expected):
    got = np.asarray(actual.split(), dtype=np.uint64)
    want = np.ravel(expected).view(np.uint64)
    if got.shape != want.shape:
        return False
    nan = np.isnan(want.view(np.float64))
    return (np.array_equal(got[~nan], want[~nan]) and np.isnan(got[nan].view(np.float64)).all()
            and ((got[nan] & np.uint64(1 << 51)) != 0).all())

records = []
expected = []
with warnings.catch_warnings(), np.errstate(all="ignore"):
    warnings.simplefilter("ignore", RuntimeWarning)
    for p, a, axis, d, keep in cases:
        records.append("|".join((encoded(a.shape), "*" if axis is None else str(axis),
                                 str(d), str(int(keep)), encoded(p.view(np.int64)))))
        expected.append([op(a, axis=axis, ddof=d, keepdims=keep) for op in (np.var, np.std)])

if len(sys.argv) < 2:
    raise SystemExit("Pass at least one compiled differential.mojo runner")
for runner in sys.argv[1:]:
    proc = subprocess.run([runner], input="\n".join(records)+"\n", capture_output=True, text=True)
    if proc.returncode:
        raise SystemExit(f"{runner} exited {proc.returncode}: {proc.stderr[-2000:]}")
    output = proc.stdout.splitlines()
    assert len(output) == len(cases), (len(output), len(cases))
    for i, row in enumerate(output):
        fields = row.split("|")
        for n, op in enumerate(("var", "std")):
            want = expected[i][n]
            if not (fields[2*n] == encoded(want.shape) and matches(fields[2*n+1], want)):
                p, a, axis, d, keep = cases[i]
                raise AssertionError((i, op, a.shape, axis, d, keep, want.ravel()[:8], fields[2*n+1][:160]))
    print(f"{runner}: {len(cases)} cases, {2*len(cases)} results match NumPy {np.__version__}")
