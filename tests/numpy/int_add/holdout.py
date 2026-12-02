"""Compare the native broadcast dyads with NumPy and Python integer arithmetic."""
import argparse
import math
import operator
import random
import subprocess
from pathlib import Path

import numpy as np


def field(values):
    return " ".join(map(str, values))


def input_array(shape, rng):
    limits = [0, 1, -1, (1 << 63) - 1, -(1 << 63), 1 << 32, -(1 << 32)]
    values = [rng.choice(limits) if rng.random() < 0.6 else rng.randrange(-(1 << 63), 1 << 63)
              for _ in range(math.prod(shape))]
    return np.array(values, dtype=np.int64).reshape(shape)


def wrapped(value):
    return (value + (1 << 63)) % (1 << 64) - (1 << 63)


def run(runners):
    assert np.__version__ == "2.5.5"
    rng = random.Random(65104)
    lines, expected = [], []
    operations = [(operator.add, np.add), (operator.sub, np.subtract), (operator.mul, np.multiply)]
    for i in range(1500):
        shape = tuple(rng.randrange(5) for _ in range(rng.randrange(5)))
        def compatible():
            suffix = shape[rng.randrange(len(shape) + 1):]
            return tuple(1 if rng.random() < 0.3 else n for n in suffix)
        bshape = compatible() if i % 3 else tuple(rng.randrange(5) for _ in range(rng.randrange(5)))
        x, y = input_array(compatible(), rng), input_array(bshape, rng)
        lines.append("|".join(map(field, [x.shape, x.flat, y.shape, y.flat])))
        try:
            left, right = np.broadcast_arrays(x, y)
        except ValueError:
            expected.extend(["error"] * len(operations))
            continue
        for operation, oracle in operations:
            reference = [wrapped(operation(int(a), int(b))) for a, b in zip(left.flat, right.flat)]
            result = oracle(x, y)
            assert result.shape == left.shape and result.dtype == np.int64 and reference == list(result.flat)
            expected.append(field(result.shape) + "|" + field(reference))
    for runner in runners:
        output = subprocess.run([str(runner.resolve())], input="\n".join(lines) + "\n",
                                capture_output=True, text=True, check=True).stdout.splitlines()
        assert len(output) == len(expected)
        for i, (actual, wanted) in enumerate(zip(output, expected)):
            assert actual == wanted, (i, lines[i // 3], actual, wanted)
        print(f"{runner.name}: {len(expected)} results, including {expected.count('error')} shape failures")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runners", nargs="+", type=Path)
    run(parser.parse_args().runners)
