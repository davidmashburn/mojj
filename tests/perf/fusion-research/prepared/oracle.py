"""Check an installed wheel using shape-polymorphic callables and normalized Float64 inputs."""
from hashlib import sha256
from pathlib import Path
import sys

import numpy as np


CASES = (
    ("numpy_sum axis 1 numpy_diff axis _1 matrix numpy_add offsets",
     lambda matrix, offsets: np.sum(np.diff(matrix + offsets, axis=-1), axis=1)),
    ("numpy_sum axis _1 numpy_diff axis 1 offsets numpy_add matrix",
     lambda matrix, offsets: np.sum(np.diff(offsets + matrix, axis=1), axis=-1)),
    ("numpy_sum axis 0 numpy_diff axis 1 matrix numpy_add offsets",
     lambda matrix, offsets: np.sum(np.diff(matrix + offsets, axis=1), axis=0)),
    ("numpy_sum axis 1 matrix numpy_add offsets",
     lambda matrix, offsets: np.sum(matrix + offsets, axis=1)),
    ("numpy_sum axis _1 numpy_diff axis _1 matrix",
     lambda matrix, offsets: np.sum(np.diff(matrix, axis=-1), axis=-1)),
)
SHAPES = ((0, 0), (0, 13), (4, 0), (3, 1), (3, 8), (3, 9), (7, 127),
          (5, 128), (5, 129), (5, 130), (3, 1025))


def main(installation):
    sys.path.insert(0, str(installation))
    import mojj

    assert Path(mojj.__file__).resolve().is_relative_to(installation)
    rng = np.random.default_rng(4838)
    digest = sha256()
    count = 0
    for phrase, reference in CASES:
        call = mojj.prepare(phrase)
        uses_offsets = "offsets" in phrase
        for rows, columns in SHAPES:
            data = rng.standard_normal((rows, columns))
            data[:, 1::3] *= 2.**42
            offsets = rng.standard_normal(columns)[::-1]
            for matrix in (data.copy(), data[:, ::-1], np.asfortranarray(data),
                           np.broadcast_to(data[:1], data.shape)):
                arguments = {"matrix": matrix}
                if uses_offsets:
                    arguments["offsets"] = offsets
                actual = call(**arguments)
                expected = reference(np.ascontiguousarray(matrix), np.ascontiguousarray(offsets))
                assert actual.dtype == expected.dtype and actual.shape == expected.shape
                assert actual.flags.owndata
                np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
                digest.update(actual.tobytes())
                count += 1
        if uses_offsets:
            for matrix, offsets in ((np.ones((2, 3)), np.ones(4)), (np.array(1.), np.array(2.))):
                try:
                    call(matrix=matrix, offsets=offsets)
                except ValueError as error:
                    digest.update(str(error).encode())
                else:
                    raise AssertionError("expected a shape or axis error")
    print(count, "calls passed", np.__version__, digest.hexdigest())


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())
