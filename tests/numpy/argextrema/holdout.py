"""Compare compiled default/strict runners with NumPy 2.5.5 and Python lane ordering."""
import itertools
import math
import subprocess
import sys
from pathlib import Path

import numpy as np


def field(items):
    return " ".join(map(str, items))


def first_index(values, minimum):
    # One ordering key puts every NaN first. Python's min preserves the first
    # equal key, independently of NumPy's SIMD reduction and Mojo's traversal.
    return min(range(len(values)), key=lambda i: (
        (0, 0) if isinstance(values[i], float) and math.isnan(values[i]) else
        (1, values[i] if minimum else -values[i])))


def reference(a, axis, keep, minimum):
    rank = a.ndim
    if axis is not None and not -max(1, rank) <= axis < max(1, rank):
        return "numpy axis out of range", 0
    if rank == 0:
        return "ok||0", 1
    if axis is None:
        extent = a.size
        output = (1,) * rank if keep else ()
        lanes = [a.ravel(order="C").tolist()]
    else:
        axis %= rank
        extent = a.shape[axis]
        reduced = a.shape[:axis] + a.shape[axis + 1:]
        output = a.shape[:axis] + (1,) + a.shape[axis + 1:] if keep else reduced
        # Enumerate coordinates directly. This oracle never computes flat
        # base addresses or strides across an axis.
        lanes = ([a[coords[:axis] + (i,) + coords[axis:]].item() for i in range(extent)]
                 for coords in itertools.product(*(range(n) for n in reduced)))
    if extent == 0:
        op = "argmin" if minimum else "argmax"
        return f"attempt to get {op} of an empty sequence", 0
    indices = [first_index(lane, minimum) for lane in lanes]
    return f"ok|{field(output)}|{field(indices)}", len(indices)


def numpy_result(a, axis, keep, minimum):
    op = np.argmin if minimum else np.argmax
    try:
        result = op(a, axis=axis, keepdims=keep)
    except np.exceptions.AxisError:
        return "numpy axis out of range"
    except ValueError as error:
        return str(error)
    assert result.dtype == np.int64
    return f"ok|{field(result.shape)}|{field(result.ravel())}"


def fixtures(dtype):
    rng = np.random.default_rng(703190)
    if dtype == np.float64:
        specials = np.array([0, 1 << 63, 1, (1 << 63) + 1, 0x7ff0000000000000,
                             0xfff0000000000000, 0x7ff0000000000042, 0xfff8000000001234,
                             0x7fefffffffffffff, 0xffefffffffffffff], np.uint64).view(dtype)
    elif dtype == np.bool_:
        specials = np.array([False, True])
    else:
        lim = np.iinfo(dtype)
        specials = np.array([0, -1, 1, 2**53, 2**53 + 1, lim.min, lim.max], dtype)
    for shape in [(), (0,), (1,), (0, 0), (3, 0), (0, 3), (0, 2, 0), (2, 0, 3),
                  (3, 5), (2, 7, 3), (3, 1, 2, 4), (1,) * 63 + (2,)]:
        size = math.prod(shape)
        if dtype == np.bool_:
            for bit in (True, False):
                yield np.full(shape, bit, dtype)
            yield rng.choice(specials, size).reshape(shape)
            continue
        for values in (rng.choice(specials, size), rng.integers(-3, 4, size).astype(dtype),
                       rng.bit_generator.random_raw(size).view(dtype)):
            yield values.reshape(shape)

    for n in [2, 7, 8, 9, 15, 16, 17, 31, 32, 33, 127, 128, 129, 257, 8191, 8192, 8193]:
        if dtype == np.bool_:
            for bit in (False, True):
                for pos in (n // 2, n - 1):
                    values = np.full(n, bit, dtype)
                    values[pos] = not bit
                    yield values
            continue
        for x, y in ((-3, 4), (0, -0.0) if dtype == np.float64 else (2**53 + 1, 2**53),
                     (specials[-1], specials[-2])):
            values = np.full(n, x, dtype)
            values[n // 2:] = y
            yield values
        if dtype == np.float64:
            values = rng.normal(size=n)
            values[n // 2 - 1] = specials[6]
            values[-1] = specials[7]
            yield values
    for words in itertools.product(specials[:4], repeat=3):
        yield np.array(words, dtype)


def main(runners):
    if np.__version__ != "2.5.5" or not runners:
        raise SystemExit("Use NumPy 2.5.5 and pass compiled differential runner paths")
    records, expected = [], []
    atoms = rejects = 0
    for dtype, tag in ((np.float64, "f"), (np.int64, "i"), (np.bool_, "b")):
        for a in fixtures(dtype):
            data = a.ravel().astype(np.int64) if dtype == np.bool_ else a.ravel().view(np.int64)
            axes = [None, *range(-a.ndim - 1, a.ndim + 1)]
            if a.ndim == 0:
                axes.extend((-2, 1))
            for axis, keep in itertools.product(axes, (False, True)):
                record = "|".join((tag, field(a.shape),
                                   "*" if axis is None else str(axis), str(int(keep)),
                                   field(data)))
                records.append(record)
                for minimum in (True, False):
                    want, count = reference(a, axis, keep, minimum)
                    assert numpy_result(a, axis, keep, minimum) == want, (record[:150], want)
                    expected.append(want)
                    atoms += count
                    rejects += not want.startswith("ok|")
    data = "\n".join(records)
    for runner in runners:
        proc = subprocess.run([Path(runner).resolve()], input=data, capture_output=True,
                              text=True, check=True)
        for i, (got, want) in enumerate(zip(proc.stdout.splitlines(), expected, strict=True)):
            assert got == want, (i, records[i // 2][:160], got, want)
        print(f"{runner}: {len(expected)} reductions, {atoms} indices, {rejects} expected rejections")


if __name__ == "__main__":
    main(sys.argv[1:])
