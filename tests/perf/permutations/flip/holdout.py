"""Check owned flips against NumPy's shape, dtype and unmodified atom bits."""

import argparse
import itertools
import math
from pathlib import Path
import random
import subprocess
import tempfile

import numpy as np


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
DTYPES = {"float": np.float64, "int": np.int64, "bool": np.bool_}
WORDS = (0, 1 << 63, 0x7FF0000000000013, 0xFFF0000000000201, 0x7FF8000000000007,
         0xFFF8000000000043, 0x7FF0000000000000, 0xFFF0000000000000)


def field(a):
    return " ".join(map(str, a))


def atoms(a):
    values = a.ravel()
    return values.view(np.int64) if a.dtype == np.float64 else values.astype(np.int64)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidate", choices=("swap", "gather"))
    candidate = parser.parse_args().candidate
    if np.__version__ != "2.5.5":
        raise RuntimeError("This oracle requires NumPy 2.5.5")
    rng = random.Random(291544)
    shapes = [(), (1,), (0,), (2, 3), (1, 3, 2, 4), (3, 1, 5, 1, 2), (2,) * 8,
              (1,) * 62 + (3, 4), (2,) + (1,) * 61 + (1, 3), (0,) + (1,) * 63]
    shapes += [tuple(rng.randrange(4) for _ in range(rng.randrange(8))) for _ in range(150)]
    rows, ans = [], []
    for shape, (kind, dtype) in itertools.product(shapes, DTYPES.items()):
        size, rank = math.prod(shape), len(shape)
        if kind == "float":
            words = [rng.getrandbits(64) if i % 2 else rng.choice(WORDS) for i in range(size)]
            a = np.array(words, dtype=np.uint64).view(np.float64).reshape(shape)
        elif kind == "int":
            a = np.array([rng.randrange(-2**63, 2**63) for _ in range(size)], dtype=dtype).reshape(shape)
        else:
            a = np.array(rng.choices([True, False], k=size), dtype=dtype).reshape(shape)
        cases = [("all", None), ("ud", None), ("lr", None), ("tuple", ()), ("tuple", (rank,)),
                 ("single", -rank-1), ("single", rank)]
        if rank:
            axes = rng.sample(range(rank), rng.randrange(rank + 1))
            cases += [("single", -1), ("single", 0), ("tuple", tuple(range(rank))),
                      ("tuple", tuple(i-rank if j%2 else i for j, i in enumerate(axes))),
                      ("tuple", tuple(range(0, rank, 2))), ("tuple", (-1, rank-1))]
        for op, axis in cases:
            axis_text = field(axis) if isinstance(axis, tuple) else str(axis)
            rows.append("|".join([op, kind, field(shape), field(atoms(a)), axis_text]))
            try:
                if op == "ud":
                    out = np.flipud(a)
                elif op == "lr":
                    out = np.fliplr(a)
                else:
                    out = np.flip(a, axis=axis)
            except (ValueError, IndexError):
                ans.append("error")
            else:
                ans.append("|".join([kind, field(out.shape), field(atoms(out))]))
    with tempfile.TemporaryDirectory() as tmp:
        binary = Path(tmp) / "flip"
        for mode, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src", "-I", HERE / candidate,
                            HERE / "differential.mojo", "-o", binary], cwd=ROOT, check=True)
            got = subprocess.check_output([binary], input="\n".join(rows), text=True).splitlines()
            for i, (actual, expected) in enumerate(zip(got, ans, strict=True)):
                if actual != expected:
                    raise AssertionError((i, rows[i], actual, expected))
            print(f"{mode}: {len(rows)} flips, {ans.count('error')} expected errors")


if __name__ == "__main__":
    main()
