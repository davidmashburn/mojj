"""Compare owned axis permutations against NumPy values, shapes and errors."""

from pathlib import Path
import random
import subprocess
import tempfile

import numpy as np


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


def field(values):
    return " ".join(map(str, values))


def signed(word):
    return word - (1 << 64) if word >= 1 << 63 else word


def fixture(rng, dtype, shape):
    n = int(np.prod(shape, dtype=object))
    words = [signed(rng.getrandbits(64)) for _ in range(n)]
    if dtype == "float":
        sentinels = [0x8000000000000000, 0x7ff0000000000025, 0xfff8000000000020]
        for i in range(min(n, len(sentinels))):
            words[i] = signed(sentinels[i])
        values = np.array(words, dtype=np.int64).view(np.float64)
    elif dtype == "bool":
        words = [word & 1 for word in words]
        values = np.array(words, dtype=np.bool_)
    else:
        values = np.array(words, dtype=np.int64)
    return words, values.reshape(shape)


def operations(rng, rank):
    def signed_axes(axes):
        return [a - rank if rng.randrange(2) else a for a in axes]

    axes = list(range(rank))
    yield "reverse", [], []
    rng.shuffle(axes)
    yield "transpose", signed_axes(axes), []
    count = rng.randrange(rank + 1)
    yield "move", signed_axes(rng.sample(axes, count)), signed_axes(rng.sample(axes, count))
    yield "move", [], []
    if rank:
        yield "swap", signed_axes([rng.choice(axes)]), signed_axes([rng.choice(axes)])
        yield "transpose", axes[:-1], []
    yield "swap", [rank], [-1]
    yield "move", [0], []
    if rank >= 2:
        yield "transpose", [0, -rank, *range(2, rank)], []
        yield "move", [0, 1], [0, -rank]


def expected(op, array, a, b, dtype):
    try:
        if op == "reverse":
            out = np.transpose(array)
        elif op == "transpose":
            out = np.transpose(array, a)
        elif op == "swap":
            out = np.swapaxes(array, a[0], b[0])
        else:
            out = np.moveaxis(array, a, b)
    except (IndexError, ValueError):
        return "error"
    order = out.ravel()
    bits = order.view(np.int64) if dtype == "float" else order.astype(np.int64)
    return "|".join((dtype, field(out.shape), field(bits)))


def main():
    rng = random.Random(70524)
    rows, answers = [], []
    dims = [(), (1,), (0,), (2, 4), (3, 0, 2), (1,) * 64, (1,) * 63 + (0,)]
    for _ in range(300):
        dims.append(tuple(rng.randrange(4) for _ in range(rng.randrange(8))))
    for shape in dims:
        for dtype in ("bool", "int", "float"):
            words, array = fixture(rng, dtype, shape)
            for op, a, b in operations(rng, len(shape)):
                rows.append("|".join((op, dtype, field(shape), field(words), field(a), field(b))))
                answers.append(expected(op, array, a, b, dtype))
    with tempfile.TemporaryDirectory() as scratch:
        binary = Path(scratch) / "replay"
        for mode, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            str(HERE / "differential.mojo"), "-o", str(binary)], cwd=ROOT, check=True)
            results = subprocess.run([binary], input="\n".join(rows), text=True,
                                     capture_output=True, check=True).stdout.splitlines()
            for i, (got, want) in enumerate(zip(results, answers, strict=True)):
                if got != want:
                    raise AssertionError((i, rows[i], got, want))
            print(f"{mode}: {len(rows)} comparisons, {answers.count('error')} expected errors")


if __name__ == "__main__":
    main()
