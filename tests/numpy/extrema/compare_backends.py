"""Compare default and strict Mojo to NumPy 2.5.5 and a deterministic bit oracle."""

import itertools
import math
from pathlib import Path
import platform
import subprocess
import tempfile

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SIGN = 1 << 63
QUIET = 1 << 51
EXP = 0x7ff0000000000000
MASK = (1 << 64) - 1


def oracle(lane, minimum):
    """Select the first NaN or use the ordering of IEEE bit representations."""
    if len(lane) == 1:
        return int(lane[0])
    values = list(map(int, lane))
    for word in values:
        if (word & ~SIGN) > EXP:
            return word | QUIET
    def key(word):
        return MASK ^ word if word & SIGN else word | SIGN
    return (min if minimum else max)(values, key=key)


def cases():
    rng = np.random.default_rng(328415)
    shapes = [(), (0,), (0, 0), (0, 3), (5, 0), (0, 3, 0), (2, 3, 5),
              (17, 3), (3, 17), (2, 1, 17), (2, 17, 2), (17, 1, 2)]
    lengths = (1, 2, 3, 4, 7, 8, 9, 15, 16, 17, 31, 32, 33,
               63, 64, 65, 127, 128, 129, 8191, 8192, 8193, 16385)
    shapes.extend((n,) for n in lengths)
    patterns = [
        [0, SIGN, 0, SIGN, SIGN, 0],
        [EXP, SIGN|EXP, 1, SIGN|1, 0, SIGN],
        [0, 0, EXP|QUIET|0x111, SIGN|EXP|QUIET|0x222, 1, 0],
        [EXP|0x333, EXP|QUIET|0x444, SIGN|EXP|0x555, 0],
        [EXP|0x666],
        [SIGN|EXP|QUIET|0x777],
        rng.bit_generator.random_raw(89),
        rng.integers(-3, 4, size=97).astype(np.float64).view(np.uint64),
    ]
    for shape in shapes:
        rank = len(shape)
        axes = [None, *range(-rank, rank)] if rank else [None, -1, 0]
        axes.extend([-rank-2, rank+1])
        for axis, keep, pattern in itertools.product(axes, (False, True), patterns):
            yield shape, axis, keep, np.asarray(pattern, dtype=np.uint64)


def field(items):
    return " ".join(map(str, items))


def expected(shape, axis, keep, pattern, minimum):
    a = np.resize(pattern, math.prod(shape)).reshape(shape)
    with np.errstate(all="ignore"):
        try:
            out = (np.min if minimum else np.max)(a.view(np.float64), axis=axis, keepdims=keep)
        except np.exceptions.AxisError:
            return "axis out of range"
        except ValueError as exc:
            assert "no identity" in str(exc)
            return "no identity"
    if axis is None or not shape:
        lanes = [a.ravel()]
    else:
        extent = shape[axis]
        lanes = np.moveaxis(a, axis, -1).reshape(-1, extent)
    policy = [oracle(lane, minimum) for lane in lanes]
    numpy_words = np.ravel(out).view(np.uint64)
    return field(np.shape(out)) + ":" + field(policy), numpy_words


def main():
    assert np.__version__ == "2.5.5"
    records, references = [], []
    for shape, axis, keep, pattern in cases():
        records.append("|".join((field(shape), "*" if axis is None else str(axis),
                                 str(int(keep)), field(pattern.view(np.int64)))))
        references.append([expected(shape, axis, keep, pattern, minimum) for minimum in (True, False)])
    for mode, flags in (("default", []), ("strict", ["--fp-mode", "contract=off"])):
        with tempfile.TemporaryDirectory() as temp:
            binary = Path(temp) / "extrema"
            subprocess.run(["pixi", "run", "mojo", "build", *flags, "-I", "src",
                            str(HERE / "differential.mojo"), "-o", str(binary)], cwd=ROOT, check=True)
            output = subprocess.run([binary], input="\n".join(records), text=True,
                                    capture_output=True, check=True).stdout.splitlines()
        payload_diffs = zero_diffs = checked = errors = 0
        for index, (row, want) in enumerate(zip(output, references, strict=True)):
            for got, ref in zip(row.split("|"), want, strict=True):
                if isinstance(ref, str):
                    assert ref in got, (index, got, ref)
                    errors += 1
                    continue
                policy, numpy_words = ref
                assert got == policy, (index, got[:200], policy[:200])
                words = np.fromstring(got.split(":")[1], sep=" ", dtype=np.uint64)
                different = words != numpy_words
                floats = numpy_words.view(np.float64)
                nan = np.isnan(floats)
                zero = floats == 0.
                assert np.all(~different | nan | zero), index
                assert np.all(np.isnan(words[different & nan].view(np.float64)))
                assert np.all(words[different & zero].view(np.float64) == 0.)
                payload_diffs += int(np.count_nonzero(different & nan))
                zero_diffs += int(np.count_nonzero(different & zero))
                checked += len(words)
        if platform.machine() == "arm64":
            assert zero_diffs == 0
        print(f"{mode}: {len(records)*2} reductions, {checked} output atoms, "
              f"{errors} expected errors, {payload_diffs} NaN-bit differences, "
              f"{zero_diffs} zero-sign differences from NumPy")


if __name__ == "__main__":
    main()
