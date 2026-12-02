"""Compare compiled differential.mojo runners against NumPy 2.5.5.

From the repository root, use the pinned oracle Python for the final command.
    pixi run mojo build -I src tests/numpy/take/differential.mojo -o /tmp/take-default
    pixi run mojo build --fp-mode contract=off -I src tests/numpy/take/differential.mojo -o /tmp/take-strict
    python tests/numpy/take/holdout.py /tmp/take-default /tmp/take-strict
"""

import itertools
import subprocess
import sys

import numpy as np


def cases():
    rng = np.random.default_rng(714132)
    shapes = [(), (0,), (1,), (5,), (2, 3, 4), (1, 3, 2, 1),
              (0, 0), (0, 2), (2, 0), (0, 2, 3), (2, 0, 3), (2, 3, 0), (0, 2, 0)]
    index_shapes = [(), (0,), (4,), (0, 3), (2, 3), (2, 1, 3)]
    for _ in range(25):
        shapes.append(tuple(map(int, rng.integers(0, 5, size=rng.integers(1, 5)))))
    for shape, index_shape in itertools.product(shapes, index_shapes):
        a = rng.bit_generator.random_raw(int(np.prod(shape, dtype=int))).view(np.float64).reshape(shape)
        for axis in [None, *range(-max(1, len(shape)), max(1, len(shape))), len(shape) + 1]:
            extent = (a.size if axis is None else shape[axis] if shape and axis < len(shape)
                      else 1)
            limits = np.iinfo(np.int64)
            boundary = list(dict.fromkeys([limits.min, -extent - 1, -extent, -1,
                                           0, extent - 1, extent, extent + 1, limits.max]))
            indices = rng.choice(boundary, size=index_shape)
            legal = rng.integers(-max(1, extent), max(1, extent), size=index_shape)
            for mode in ("raise", "wrap", "clip"):
                yield a, indices, axis, mode
            yield a, legal, axis, "raise"


def encoded(items):
    return " ".join(map(str, items))


def expected(a, i, axis, mode):
    if (mode == "wrap" and axis in [None, *range(-max(1, a.ndim), max(1, a.ndim))]
            and i.size and np.any((i == np.iinfo(np.int64).min) | (i == np.iinfo(np.int64).max))):
        extent = a.size if axis is None else a.shape[axis] if a.ndim else 1
        if extent:
            # The pinned C wrap implementation repeatedly adds/subtracts extent.
            # Reduce extreme values with Python integers before invoking NumPy.
            i = np.array([int(v) % extent for v in i.ravel()], dtype=np.int64).reshape(i.shape)
    try:
        got = np.take(a, i, axis=axis, mode=mode)
    except np.exceptions.AxisError:
        return "axis out of range"
    except IndexError as exc:
        return "empty axis" if "non-empty" in str(exc) else "out of bounds"
    words = got.ravel().astype(np.uint64) if got.dtype == np.bool_ else got.ravel().view(np.uint64)
    return f"{got.dtype}|{encoded(got.shape)}|{encoded(words)}"


def main(runners):
    if np.__version__ != "2.5.5" or not runners:
        raise SystemExit("Use NumPy 2.5.5 and pass at least one compiled runner path")
    records = []
    answers = []
    for a, indices, axis, mode in cases():
        words = a.view(np.int64)
        for typed in (a, words, (words & 1).astype(np.bool_)):
            payload = typed.astype(np.int64) if typed.dtype == np.bool_ else typed.view(np.int64)
            records.append("|".join((encoded(typed.shape), encoded(payload.ravel()),
                                     encoded(indices.shape), encoded(indices.ravel()),
                                     "*" if axis is None else str(axis), mode, str(typed.dtype))))
            answers.append(expected(typed, indices, axis, mode))
    for runner in runners:
        proc = subprocess.run([runner], input="\n".join(records)+"\n", text=True,
                              capture_output=True, check=True)
        for pos, (line, answer) in enumerate(zip(proc.stdout.splitlines(), answers, strict=True)):
            if not (line == answer or (line.startswith("error|") and "|" not in answer and answer in line)):
                raise AssertionError((pos, records[pos], answer, line))
        success = sum("|" in answer for answer in answers)
        print(f"{runner}: {len(records)} cases, {success} exact arrays and {len(records)-success} expected errors")


if __name__ == "__main__":
    main(sys.argv[1:])
