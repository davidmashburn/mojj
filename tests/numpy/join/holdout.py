"""Replay joins against NumPy, checking result dtype, shape and every atom's bits."""

import itertools
import math
from pathlib import Path
import random
import subprocess
import tempfile

import numpy as np


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
DTYPES = [np.bool_, np.int64, np.float64]
NAMES = {np.dtype(kind): name for kind, name in zip(DTYPES, ["bool", "int", "float"])}
FLOAT_BITS = [0, 1 << 63, 0x7FF0000000000000, 0xFFF0000000000000,
              0x7FF0000000000013, 0xFFF0000000000021, 0x7FF800000000002A, 0xFFF800000000007B]
INTS = [-(1 << 63), (1 << 63) - 1, -(1 << 53) - 3, (1 << 53) + 1, -1, 0, 1]


def array(rng, shape, dtype):
    size = math.prod(shape)
    if dtype == np.float64:
        words = [rng.choice(FLOAT_BITS) if i % 4 else rng.getrandbits(64) for i in range(size)]
        return np.array(words, dtype=np.uint64).view(dtype).reshape(shape)
    pool = INTS if dtype == np.int64 else [0, 1]
    return np.array(rng.choices(pool, k=size), dtype=dtype).reshape(shape)


def fields(a, delim):
    raw = a.ravel().view(np.int64) if a.dtype == np.float64 else a.ravel().astype(np.int64)
    return delim.join([NAMES[a.dtype], " ".join(map(str, a.shape)), " ".join(map(str, raw))])


def main():
    rng = random.Random(393814)
    cases, expected = [], []

    def add(name, axis, operands):
        cases.append("|".join([name, "flat" if axis is None else str(axis),
                               *(fields(a, "/") for a in operands)]))
        function = np.stack if name == "stack" else np.concatenate
        try:
            result = function(operands, axis=axis)
        except (IndexError, ValueError):
            expected.append("error")
        else:
            expected.append(fields(result, "|"))

    for rank in (0, 1, 2, 3, 4, 8, 63, 64):
        shape = (1,) * rank
        for kinds in itertools.product(DTYPES, repeat=2):
            arrays = [array(rng, shape, k) for k in kinds]
            for axis in dict.fromkeys([-rank - 2, -rank - 1, -rank, -1, 0, 1, rank, rank + 1]):
                add("stack", axis, arrays)
                add("concat", axis, arrays)
            add("concat", None, arrays)

    for _ in range(1400):
        rank = rng.randrange(6)
        shape = tuple(rng.randrange(4) for _ in range(rank))
        axis = rng.randrange(max(rank, 1))
        operands = []
        for _ in range(rng.randrange(5)):
            variant = rng.randrange(5)
            dims = shape
            if variant == 1 and rank:
                dims = (*shape[:axis], rng.randrange(4), *shape[axis + 1:])
            elif variant == 2:
                dims = (1, *shape)
            operands.append(array(rng, dims, rng.choice(DTYPES)))
        add("concat", None, operands)
        for signed in {axis, axis - rank}:
            add("concat", signed, operands)
        for signed in {axis, axis - rank - 1, rank}:
            add("stack", signed, operands)

    with tempfile.TemporaryDirectory() as tmp:
        binary = Path(tmp) / "join"
        for mode, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            HERE / "differential.mojo", "-o", binary], cwd=ROOT, check=True)
            result = subprocess.run([binary], input="\n".join(cases), text=True,
                                    capture_output=True, check=True).stdout.splitlines()
            for idx, (actual, want) in enumerate(zip(result, expected, strict=True)):
                if actual != want:
                    raise AssertionError((idx, cases[idx], actual, want))
            print(f"{mode}: {len(cases)} joins, {expected.count('error')} expected errors")


if __name__ == "__main__":
    main()
