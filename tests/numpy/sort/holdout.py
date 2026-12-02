"""Check stable values (including Float64 bits), indices, shapes and errors against NumPy."""

from pathlib import Path
import math
import random
import subprocess
import tempfile

import numpy as np


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FLOAT_WORDS = (
    0x8000000000000000, 0, 0x7FF0000000000000, 0xFFF0000000000000,
    0x7FF0000000000001, 0xFFF0000000000031, 0x7FF8000000000042, 0xFFF80000000002AF,
    0xBFF0000000000000, 0x3FF0000000000000, 1, 0x8000000000000001,
)


def field(values):
    return " ".join(map(str, values))


def fixture(rng, kind, dims, distribution):
    size = math.prod(dims)
    if kind == "bool":
        values = np.array([rng.randrange(2) for _ in range(size)], dtype=np.bool_)
    elif kind == "int":
        pool = [-2**63, 2**63 - 1, -1, 0, 1, 17]
        values = np.array([rng.choice(pool) if i % 3 else rng.randrange(-2**63, 2**63)
                           for i in range(size)], dtype=np.int64)
    else:
        words = [rng.choice(FLOAT_WORDS) if i % 4 else rng.getrandbits(64)
                 for i in range(size)]
        values = np.array(words, dtype=np.uint64).view(np.float64)
    if distribution == 1:
        values = np.sort(values, kind="stable")
    elif distribution == 2:
        values = np.sort(values, kind="stable")[::-1]
    elif distribution == 3 and size:
        values[:] = values[:1]
    return values.reshape(dims)


def atoms(array):
    contiguous = array.ravel()
    return contiguous.view(np.int64) if array.dtype == np.float64 else contiguous.astype(np.int64)


def main():
    rng = random.Random(431601)
    dims = [(), (0,), (1,), (1,) * 64, (1,) * 62 + (0, 4), (3, 5, 11), (2, 129),
            (31, 3), (257,), (1024,), (2049,)]
    dims.extend((length,) for length in (7, 15, 16, 17, 31, 32, 33, 255, 256, 257, 2048) for _ in range(4))
    for _ in range(160):
        shape = tuple(rng.randrange(5) for _ in range(rng.randrange(7)))
        dims.append(shape)
    rows, answers = [], []
    for number, shape in enumerate(dims):
        for kind in ("int", "float", "bool"):
            array = fixture(rng, kind, shape, number % 4)
            prefix = f"{kind}|{field(shape)}|{field(atoms(array))}"
            rank = len(shape)
            axes = [None, -1, 0, rank, -rank - 1]
            if rank:
                axis = rng.randrange(rank)
                axes.extend((axis, axis - rank))
            for axis in dict.fromkeys(axes):
                for name, function in (("sort", np.sort), ("argsort", np.argsort)):
                    rows.append(f"{name}|{prefix}|{axis if axis is not None else 'flat'}")
                    try:
                        out = function(array, axis=axis, kind="stable")
                    except (IndexError, ValueError):
                        answers.append("error")
                    else:
                        dtype = "int" if name == "argsort" else kind
                        answers.append(f"{dtype}|{field(out.shape)}|{field(atoms(out))}")
    with tempfile.TemporaryDirectory() as temporary:
        binary = Path(temporary) / "sort"
        for mode, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            str(HERE / "differential.mojo"), "-o", str(binary)], cwd=ROOT, check=True)
            output = subprocess.run([binary], input="\n".join(rows), text=True, capture_output=True,
                                    check=True).stdout.splitlines()
            for i, (actual, expected) in enumerate(zip(output, answers, strict=True)):
                if actual != expected:
                    raise AssertionError((i, rows[i], actual, expected))
            print(f"{mode}: {len(rows)} stable sorts, {answers.count('error')} expected errors")


if __name__ == "__main__":
    main()
