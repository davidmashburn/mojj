"""Check every axis-reduced shape, scalar type and atom against two oracles."""

import itertools
import math
import subprocess
import sys

import numpy as np


def fixtures():
    rng = np.random.default_rng(129320)
    sign = 1 << 63
    infinity = 0x7FF0000000000000
    shapes = [(), (7,), (0,), (2, 3, 5), (3, 0, 4), (3, 5, 0), (0, 7), (1, 7, 1),
              (3, 17, 9), (2, 3, 65), (1,) * 64, (127, 1, 1), (2, 1, 47, 1)]
    for _ in range(32):
        shapes.append(tuple(map(int, rng.integers(0, 4, size=rng.integers(1, 8)))))
    for shape, dtype in itertools.product(shapes, "fib"):
        size = math.prod(shape)
        raw = rng.bit_generator.random_raw(size)
        for index, word in enumerate([0, sign, 1, sign + 1, infinity, sign + infinity,
                                      infinity + 1, sign + infinity + 3,
                                      infinity + (1 << 51) + 41]):
            if index < size:
                raw[index] = word
        if dtype == "b":
            data = (raw & 1).astype(np.bool_).reshape(shape)
            words = data.ravel().astype(np.int64)
        else:
            data = raw.view(np.float64 if dtype == "f" else np.int64).reshape(shape)
            words = raw.view(np.int64)
        axes = sorted({-len(shape) - 1, -len(shape), -2, -1, 0, 1, len(shape) // 2, len(shape) - 1, len(shape)})
        for axis in axes:
            expected = []
            for classifier in (np.isfinite, np.isinf, np.isnan, np.signbit):
                mask = classifier(data)
                if dtype == "f":
                    magnitude = raw & np.uint64(sign - 1)
                    bit_masks = {np.isfinite: magnitude < infinity, np.isinf: magnitude == infinity,
                                 np.isnan: magnitude > infinity, np.signbit: (raw >> np.uint64(63)) != 0}
                    independent = bit_masks[classifier]
                elif classifier is np.signbit and dtype == "i":
                    independent = words < 0
                else:
                    independent = np.full(size, classifier is np.isfinite, dtype=np.bool_)
                assert np.array_equal(independent.reshape(shape), mask)
                for reducer in (np.any, np.all, np.count_nonzero):
                    try:
                        ref = np.asarray(reducer(mask, axis=axis))
                    except (IndexError, ValueError):
                        expected.append("error:numpy axis out of range")
                        continue
                    is_count = reducer is np.count_nonzero
                    assert ref.dtype == (np.int64 if is_count else np.bool_)
                    if data.ndim:
                        lanes = np.moveaxis(mask, axis, -1)
                        model = [list(map(bool, lanes[index])) for index in np.ndindex(lanes.shape[:-1])]
                    else:
                        model = [[bool(mask)]]
                    want = [sum(v) if is_count else (any(v) if reducer is np.any else all(v)) for v in model]
                    assert ref.ravel().tolist() == want
                    expected.append(":".join(["i" if is_count else "b", ",".join(map(str, ref.shape)),
                                              ",".join(str(int(v)) for v in want)]))
            yield "|".join((dtype, " ".join(map(str, shape)), " ".join(map(str, words)), str(axis))), "|".join(expected)


if __name__ == "__main__":
    assert np.__version__ == "2.5.5"
    examples = list(fixtures())
    for program in sys.argv[1:]:
        data = "\n".join(row for row, _ in examples) + "\n"
        result = subprocess.check_output([program], input=data, text=True).splitlines()
        for (line, expected), out in zip(examples, result, strict=True):
            assert out == expected, (line[:120], expected[:120], out[:120])
        public = sum(row.rsplit("|", 1)[1] in {"-2", "-1", "0", "1"} for row, _ in examples)
        print(program, len(examples) * 12, "typed signed-axis comparisons and", 12 * public,
              "public Expr comparisons against separate public verbs and NumPy")
