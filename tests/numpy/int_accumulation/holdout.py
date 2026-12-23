"""Check Int64 scans, differences and integral reductions against pinned NumPy and modular scalar arithmetic."""
import argparse
import itertools
import math
import operator
import random
import subprocess
from pathlib import Path

import numpy as np


def field(values):
    return " ".join(map(str, values))


def wrap(n):
    return (n + 2**63) % 2**64 - 2**63


def verify_lane(source, result, axis, operation):
    if operation is operator.sub:
        moved = np.moveaxis(source, axis, -1)
    else:
        moved = np.moveaxis(source.reshape(-1) if axis is None or not source.ndim else source,
                            0 if axis is None else axis, -1)
    actual = np.moveaxis(result, 0 if axis is None else axis, -1)
    for index in np.ndindex(moved.shape[:-1]):
        lane = list(map(int, moved[index]))
        if operation is operator.sub:
            expected = [wrap(b-a) for a, b in zip(lane, lane[1:])]
        else:
            total = 0 if operation is operator.add else 1
            expected = []
            for value in lane:
                total = wrap(operation(total, value))
                expected.append(total)
        assert list(actual[index]) == expected


def cases():
    rng = random.Random(91074)
    boundary = [0, 1, -1, -2**63, 2**63-1, 2**32, -2**32]
    for _ in range(900):
        shape = tuple(rng.randrange(5) for _ in range(rng.randrange(6)))
        values = [rng.choice(boundary) if rng.random() < .65 else rng.randrange(-2**63, 2**63)
                  for _ in range(math.prod(shape))]
        x = np.array(values, dtype=np.int64).reshape(shape)
        rank = len(shape)
        for option in {99, -rank-1, rank, rng.randrange(-max(rank, 1), max(rank, 1))}:
            yield x, option
    for rank in range(5):
        for shape in itertools.product(range(4), repeat=rank):
            x = np.resize(np.array([2**63-1, 1, -2, -2**63, 0, -1, 5], np.int64), shape)
            for option in (99, *range(-rank-1, rank+1)):
                yield x, option


def main(runners):
    assert np.__version__ == "2.5.5"
    operations = [(operator.add, np.cumsum), (operator.mul, np.cumprod), (operator.sub, np.diff)]
    expected, requests = [], []
    for x, option in cases():
        requests.append("|".join((field(x.shape), field(x.flat), str(option))))
        for operation, api in operations:
            axis = (-1 if operation is operator.sub else None) if option == 99 else option
            try:
                result = api(x, axis=axis)
            except (ValueError, IndexError):
                expected.append("error")
                continue
            verify_lane(x, result, axis, operation)
            assert result.dtype == np.int64
            expected.append(field(result.shape) + "|" + field(result.flat))
        mask = x < 0
        difference_axis = -1 if option == 99 else option
        try:
            changed = np.diff(mask, axis=difference_axis)
        except (ValueError, IndexError):
            expected.append("error")
        else:
            moved = np.moveaxis(mask, difference_axis, -1)
            assert changed.dtype == np.bool_
            np.testing.assert_array_equal(np.moveaxis(changed, difference_axis, -1),
                                          moved[..., 1:] != moved[..., :-1])
            expected.append(field(changed.shape) + "|" + field(map(int, changed.flat)))
        reduction_axis = None if option == 99 else option
        for operation, api in operations[:2]:
            try:
                result = api(mask, axis=reduction_axis)
            except (ValueError, IndexError):
                expected.append("error")
                continue
            verify_lane(mask, result, reduction_axis, operation)
            assert result.dtype == np.int64
            expected.append(field(result.shape) + "|" + field(result.flat))
        for keep in (False, True):
            for values in (x, mask):
                for reduce in (np.sum, np.prod, np.nansum, np.nanprod):
                    try:
                        total = reduce(values, axis=reduction_axis, keepdims=keep)
                    except np.exceptions.AxisError:
                        expected.append("error")
                        continue
                    assert total.dtype == np.int64
                    expected.append(field(total.shape) + "|" + field(total.flat))
    # Three scans/differences per dtype and four reductions per dtype and shape policy.
    per_request = 3 * 2 + 4 * 2 * 2
    assert len(expected) == len(requests) * per_request
    for runner in runners:
        output = subprocess.run([str(runner.resolve())], input="\n".join(requests) + "\n",
                                text=True, capture_output=True, check=True).stdout.splitlines()
        assert len(output) == len(expected)
        for i, (a, b) in enumerate(zip(output, expected)):
            assert a == b, (requests[i // per_request], i % per_request, a, b)
        print(f"{runner.name}: {len(expected)} results including {expected.count('error')} errors")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runners", type=Path, nargs="+")
    main(parser.parse_args().runners)
