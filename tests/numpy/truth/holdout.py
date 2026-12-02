"""Compare native Bool/Int64 truth reductions to NumPy and explicit scalar lanes."""

import itertools
import math
from pathlib import Path
import subprocess
import tempfile

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SIGN = 1 << 63
EXP = 0x7ff0000000000000


def field(values):
    return " ".join(map(str, values))


def coordinates(shape):
    return itertools.product(*(range(n) for n in shape))


def model(words, shape, axis, keep, dt):
    if axis is not None:
        rank = max(1, len(shape))
        if axis < -rank or axis >= rank:
            raise ValueError
        axis %= rank
    if not shape:
        dims = ()
    elif axis is None:
        dims = (1,) * len(shape) if keep else ()
    else:
        dims = shape[:axis] + ((1,) if keep else ()) + shape[axis + 1:]
    values = {i: [] for i in coordinates(dims)}
    for i, word in zip(coordinates(shape), words, strict=True):
        out = ()
        if axis is None and keep:
            out = (0,) * len(shape)
        elif axis is not None and shape:
            out = i[:axis] + ((0,) if keep else ()) + i[axis + 1:]
        value = int(word)
        values[out].append((value & (SIGN - 1)) != 0 if dt == "f" else value != 0)
    return dims, [[int(f(v)) for v in values.values()] for f in (sum, any, all)]


def cases(rng):
    shapes = [(), (0,), (1,), (2,), (2, 0, 3), (0, 1, 0), (3, 5, 7), (2, 1, 8, 1),
              (1, 2, 3, 1, 5), (2,) + (1,) * 62 + (3,), (33, 9), (4, 13, 5), (511,)]
    special = np.array([0, SIGN, 1, SIGN + 1, EXP, SIGN | EXP,
                        EXP | 1, SIGN | EXP | (1 << 51) | 0xabc],
                       dtype=np.uint64)
    for shape, dtype in itertools.product(shapes, ("f", "b", "i")):
        n = math.prod(shape)
        patterns = [np.zeros(n, dtype=np.uint64), np.ones(n, dtype=np.uint64),
                    rng.bit_generator.random_raw(n), rng.choice(special, size=n)]
        for bits in patterns:
            if dtype == "b":
                a = (bits & 1).astype(np.bool_).reshape(shape)
                words = a.ravel().astype(np.int64)
            else:
                words = bits.view(np.int64)
                a = bits.view(np.float64 if dtype == "f" else np.int64).reshape(shape)
            axes = list(range(-len(shape), len(shape))) if len(shape) <= 6 else [-64, -32, -1, 0, 31, 63]
            if not shape:
                axes = [-1, 0]
            axes.extend([None, len(shape) + 1, -len(shape) - 2])
            for axis, keep in itertools.product(axes, (False, True)):
                record = "|".join((dtype, field(shape), field(words), "*" if axis is None else str(axis), str(int(keep))))
                fns = np.count_nonzero, np.any, np.all
                try:
                    dims, outputs = model(words, shape, axis, keep, dtype)
                except ValueError:
                    for f in fns:
                        try:
                            f(a, axis=axis, keepdims=keep)
                        except np.exceptions.AxisError:
                            continue
                        raise AssertionError((f, shape, axis))
                    yield record, ";".join(["error|numpy axis out of range"] * len(fns)), 0
                    continue
                expected = []
                for f, output, dt in zip(fns, outputs, ("i", "b", "b"), strict=True):
                    ref = np.asarray(f(a, axis=axis, keepdims=keep))
                    assert ref.dtype == (np.int64 if dt == "i" else np.bool_)
                    assert ref.shape == dims and ref.ravel().tolist() == output
                    expected.append("|".join((dt, field(dims), field(output))))
                yield record, ";".join(expected), sum(map(len, outputs))


def main():
    assert np.__version__ == "2.5.5"
    with np.errstate(all="ignore"):
        samples = list(cases(np.random.default_rng(70931)))
    for name, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
        with tempfile.TemporaryDirectory() as directory:
            exe = Path(directory) / "truth"
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            str(HERE / "differential.mojo"), "-o", str(exe)], check=True, cwd=ROOT)
            results = subprocess.run([exe], input="\n".join(r for r, _, _ in samples),
                                     text=True, capture_output=True, check=True).stdout.splitlines()
        for i, (result, (_, expected, _)) in enumerate(zip(results, samples, strict=True)):
            assert result == expected, (i, result[:180], expected[:180])
        errors = sum(s.startswith("error") for _, s, _ in samples)
        print(f"{name}: {3*(len(samples)-errors)} successful reductions, {sum(n for _, _, n in samples)} "
              f"result atoms; {3*errors} invalid axis results")


if __name__ == "__main__":
    main()
