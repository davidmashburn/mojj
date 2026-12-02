"""Check predicates and where with NumPy 2.5.5 plus IEEE and coordinate models."""

import itertools
import math
from pathlib import Path
import subprocess
import tempfile

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MASK = (1 << 64) - 1
EXP = 0x7ff0000000000000
SIGN = 1 << 63
SPECIAL = np.array([0, SIGN, 1, SIGN | 1, EXP - 1, EXP, SIGN | EXP,
                    EXP + 1, SIGN | EXP | 123, EXP | (1 << 51) | 97], dtype=np.uint64)


def field(values):
    return " ".join(map(str, values))


def data(rng, dtype, shape):
    size = math.prod(shape)
    if dtype == "b":
        a = rng.integers(0, 2, size, dtype=np.int8).astype(np.bool_)
    else:
        words = rng.bit_generator.random_raw(size)
        words[::3] = rng.choice(SPECIAL, len(words[::3]))
        a = words.view(np.float64 if dtype == "f" else np.int64)
    return a.reshape(shape)


def words(a):
    return a.astype(np.int64) if a.dtype == np.bool_ else a.view(np.int64)


def encoded(dtype, shape, values):
    return "|".join((dtype, field(shape), field(values)))


def predicate_cases(rng):
    shapes = [(), (0,), (2, 0, 3), (3, 4, 5), (32, 3), (4096,), (1,) * 64]
    for dt, shape in itertools.product(("b", "i", "f"), shapes):
        a = data(rng, dt, shape)
        raw = words(a).ravel().tolist()
        planes = [[], [], [], []]
        for word in raw:
            if dt == "f":
                u = word & MASK
                magnitude = u & ~SIGN
                tests = magnitude < EXP, magnitude == EXP, magnitude > EXP, bool(u & SIGN)
            else:
                tests = True, False, False, word < 0
            for plane, test in zip(planes, tests, strict=True):
                plane.append(int(test))
        expected = []
        for fn, plane in zip((np.isfinite, np.isinf, np.isnan, np.signbit), planes, strict=True):
            ref = fn(a)
            assert ref.dtype == np.bool_ and ref.shape == shape and ref.ravel().tolist() == plane
            expected.append(encoded("b", shape, plane))
        yield "p|" + encoded(dt, shape, raw), ";".join(expected), 4 * len(raw)


def common_shape(*shapes):
    dims = []
    for sizes in itertools.zip_longest(*(reversed(s) for s in shapes), fillvalue=1):
        non_unit = set(sizes) - {1}
        if len(non_unit) > 1:
            raise ValueError
        dims.append(next(iter(non_unit), 1))
    return tuple(reversed(dims))


def scalar_at(a, coordinate):
    local = coordinate[len(coordinate) - a.ndim:]
    return a[tuple(0 if dim == 1 else i for dim, i in zip(a.shape, local, strict=True))]


def selection_case(rng, shapes, dtype):
    c, x, y = [data(rng, dt, shape) for dt, shape in zip(("b", dtype, dtype), shapes, strict=True)]
    raw_x, raw_y = words(x), words(y)
    record = "|".join(("w", field(c.shape), field(words(c).ravel()), dtype,
                       field(x.shape), field(raw_x.ravel()), field(y.shape), field(raw_y.ravel())))
    try:
        shape = common_shape(*shapes)
    except ValueError:
        try:
            np.where(c, x, y)
        except ValueError:
            return record, "error|numpy_where broadcast shape mismatch", 0
        raise AssertionError(shapes)
    selected = []
    for coordinate in itertools.product(*(range(d) for d in shape)):
        source = raw_x if scalar_at(c, coordinate) else raw_y
        selected.append(int(scalar_at(source, coordinate)))
    ref = np.where(c, x, y)
    assert ref.dtype == x.dtype and ref.shape == shape and words(ref).ravel().tolist() == selected
    return record, encoded(dtype, shape, selected), len(selected)


def shapes(rng):
    small = [(), (0,), (1,), (2,), (1, 2), (2, 1), (2, 0, 1), (3, 2, 1)]
    yield from itertools.product(small, repeat=3)
    for _ in range(300):
        rank = int(rng.integers(1, 7))
        target = rng.integers(1, 5, size=rank)
        shapes = []
        for _ in range(3):
            pad = int(rng.integers(0, rank + 1))
            take = rng.integers(2, size=rank - pad)
            shapes.append(tuple(map(int, np.where(take, target[pad:], 1))))
        yield tuple(shapes)
    for positions in ((0, 29, 63), (0, 1, 2), (61, 62, 63)):
        result = []
        for axis in positions:
            dims = [1] * 64
            dims[axis] = 3
            result.append(tuple(dims))
        yield tuple(result)


def main():
    assert np.__version__ == "2.5.5"
    rng = np.random.default_rng(226703)
    predicate = list(predicate_cases(rng))
    selections = [selection_case(rng, shape, dt) for shape in shapes(rng) for dt in ("b", "i", "f")]
    cases = predicate + selections
    for name, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
        with tempfile.TemporaryDirectory() as directory:
            exe = Path(directory) / "conditions"
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            str(HERE / "differential.mojo"), "-o", str(exe)], check=True, cwd=ROOT)
            result = subprocess.run([exe], input="\n".join(rec for rec, _, _ in cases),
                                    text=True, capture_output=True, check=True).stdout.splitlines()
        for i, (got, (_, expected, _)) in enumerate(zip(result, cases, strict=True)):
            assert got == expected, (i, got[:200], expected[:200])
        print(f"{name}: {sum(n for _, _, n in predicate)} predicate bits; {len(selections)} selections, "
              f"{sum(n for _, _, n in selections)} selected atoms, "
              f"{sum(s.startswith('error') for _, s, _ in selections)} shape errors")


if __name__ == "__main__":
    main()
