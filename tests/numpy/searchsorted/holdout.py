"""Compare each native bound with NumPy 2.5.5 and an independent count oracle."""

import itertools
import math
from pathlib import Path
import subprocess
import tempfile

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


def field(values):
    return " ".join(map(str, values))


def float_order(x):
    return (1, 0.) if math.isnan(x) else (0, x)


def cases(rng, dtype):
    limits = np.iinfo(np.int64)
    floats = np.array([
        0, 1, (1 << 63), (1 << 63) + 1, 0x7ff0000000000000, 0xfff0000000000000,
        0x7ff0000000000001, 0xfff8000000000042, 0x7ff8000000000000,
    ], dtype=np.uint64).view(np.float64)
    specials = floats if dtype == np.float64 else np.array(
        [limits.min, limits.min + 1, -1, 0, 1, 2**53, 2**53 + 1, limits.max], dtype=dtype)
    for n, shape in itertools.product(
            (0, 1, 2, 3, 5, 16, 33, 129, 511),
            ((), (1,), (0,), (2, 0, 3), (2, 3, 5), (31,), (1,) * 64)):
        for pattern in range(3):
            size = n + math.prod(shape)
            if pattern == 0:
                raw = rng.choice(specials, size)
            elif pattern == 1:
                raw = rng.bit_generator.random_raw(size).view(dtype)
            else:
                raw = rng.integers(-7, 8, size=size).astype(dtype)
            order = float_order if dtype == np.float64 else int
            a = np.array(sorted(raw[:n], key=order), dtype=dtype)
            keys = raw[n:].copy()
            if n:
                keys[::3] = rng.choice(a, len(keys[::3]))
            yield a, keys.reshape(shape), order
    # Query every small combination, including every duplicate insertion site.
    for words in itertools.combinations_with_replacement(specials[:5], 5):
        order = float_order if dtype == np.float64 else int
        yield np.array(sorted(words, key=order), dtype=dtype), specials, order


def main():
    assert np.__version__ == "2.5.5"
    rng = np.random.default_rng(53197)
    records, expected = [], []
    cases_checked = atoms = 0
    for dtype in (np.float64, np.int64):
        for a, keys, order in cases(rng, dtype):
            records.append("|".join(("f" if dtype == np.float64 else "i",
                                     field(a.view(np.int64)), field(keys.shape),
                                     field(keys.ravel().view(np.int64)))))
            ordered = [order(x) for x in a.tolist()]
            for side in ("left", "right"):
                ref = np.searchsorted(a, keys, side)
                assert ref.dtype == np.int64 and ref.shape == keys.shape
                counts = []
                for x in keys.ravel().tolist():
                    k = order(x)
                    counts.append(sum(v < k for v in ordered) if side == "left"
                                  else sum(v <= k for v in ordered))
                assert counts == ref.ravel().tolist()
                expected.append(field(keys.shape) + "|" + field(counts))
                atoms += len(counts)
                cases_checked += 1
    for mode, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
        with tempfile.TemporaryDirectory() as directory:
            exe = Path(directory) / "searchsorted"
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            str(HERE / "differential.mojo"), "-o", str(exe)], cwd=ROOT, check=True)
            actual = subprocess.run([exe], input="\n".join(records), text=True,
                                    capture_output=True, check=True).stdout.splitlines()
        for i, (got, wanted) in enumerate(zip(actual, expected, strict=True)):
            assert got == wanted, (i, got, wanted)
        print(f"{mode}: {cases_checked} bounds, {atoms} insertion indices")


if __name__ == "__main__":
    main()
