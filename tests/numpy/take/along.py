"""Compare take_along_axis with pinned NumPy, including exact dtype and data bits."""

import itertools
import subprocess
import sys

import numpy as np

from holdout import encoded


def shapes(rng):
    yield (), ()
    yield (), (1,)
    yield (3, 4), ()
    yield (3, 4), (5,)
    yield (1,) * 62 + (3,), (1,) * 62 + (4,)
    for rank in range(1, 6):
        for _ in range(85):
            a = tuple(map(int, rng.integers(0, 5, rank)))
            idx = tuple(int(rng.choice([d, 1, 1, 0, 2, 4])) for d in a)
            yield a, idx
            yield a, tuple(max(1, d) for d in a)


def main(runners):
    assert np.__version__ == "2.5.5" and runners
    rng = np.random.default_rng(508413)
    inputs, wants = [], []
    for a_shape, i_shape in shapes(rng):
        words = rng.bit_generator.random_raw(int(np.prod(a_shape, dtype=int))).view(np.int64).reshape(a_shape)
        a_types = (words, words.view(np.float64), (words & 1).astype(np.bool_))
        rank = len(a_shape)
        axes = [None, -rank - 1, -rank, -1, 0, max(0, rank // 2), rank - 1, rank]
        for axis in dict.fromkeys(axes):
            extent = words.size if axis is None else (a_shape[axis] if -rank <= axis < rank else 1)
            lo, hi = np.iinfo(np.int64).min, np.iinfo(np.int64).max
            index_sets = (rng.integers(-max(1, extent), max(1, extent), size=i_shape),
                          rng.choice([lo, -extent - 1, extent, hi], size=i_shape))
            for a, idx in itertools.product(a_types, index_sets):
                payload = a.astype(np.int64) if a.dtype == np.bool_ else a.view(np.int64)
                inputs.append('|'.join([encoded(a.shape), encoded(payload.ravel()), encoded(idx.shape),
                                        encoded(idx.ravel()), '*' if axis is None else str(axis), 'along', str(a.dtype)]))
                try:
                    result = np.take_along_axis(a, idx, axis=axis)
                except (ValueError, IndexError):
                    wants.append(None)
                    continue
                bits = result.astype(np.uint64) if a.dtype == np.bool_ else result.view(np.uint64)
                wants.append('|'.join([str(result.dtype), encoded(result.shape), encoded(bits.ravel())]))
    for runner in runners:
        run = subprocess.run([runner], input='\n'.join(inputs)+'\n', text=True, capture_output=True, check=True)
        for i, (line, want) in enumerate(zip(run.stdout.splitlines(), wants, strict=True)):
            assert (line.startswith('error|') if want is None else line == want), (i, inputs[i], line, want)
        print(runner, len(wants), 'cases;', wants.count(None), 'expected errors')


if __name__ == '__main__':
    main(sys.argv[1:])
