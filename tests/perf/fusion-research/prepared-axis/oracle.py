"""Compare the installed axis schedule with its eager path and pinned NumPy."""
import collections
from pathlib import Path
import sys
from unittest.mock import patch
import warnings

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from timing import PRODUCERS, REDUCERS, sentence


def check(install):
    sys.path.insert(0, str(install))
    import mojj
    assert Path(mojj.__file__).resolve().is_relative_to(install)
    assert np.__version__ == "2.5.5"
    rng = np.random.default_rng(3947)
    counts = collections.Counter()
    for axis in (0, 1):
        for producer in PRODUCERS:
            for reducer in REDUCERS:
                # Spell the same matrix axis differently at producer and sink.
                source = sentence(reducer, axis, producer).replace(f"axis {axis}", f"axis _{2-axis}", 1)
                candidate = mojj.prepare(source)
                with patch.object(mojj._arrays, "_lower_axis_reduction", lambda _: None):
                    eager = mojj.prepare(source)
                shapes = ((0, 0), (0, 13), (4, 0), (3, 1), (1, 257),
                          (257, 1), (8, 9), (7, 127), (129, 2), (2, 130), (5, 1025))
                for shape in shapes:
                    data = np.ldexp(rng.standard_normal(shape), rng.integers(-30, 30, size=shape))
                    special = data.copy()
                    special.flat[::17] = -0.
                    special.flat[::23] = np.inf
                    special.flat[::29] = -np.inf
                    special.flat[::37] = np.nan
                    for matrix in (data, data[::-1, ::-1], np.asfortranarray(data), special):
                        offset = rng.normal(size=matrix.shape[1])[::-1]
                        arguments = {"A": matrix}
                        canonical = np.array(matrix, order="C")
                        if producer != "diff":
                            arguments["offset"] = offset
                            canonical += offset
                        if producer != "add":
                            canonical = np.diff(canonical, axis=axis)
                        expected = reducer(canonical, axis=axis)
                        actual = candidate(**arguments)
                        control = eager(**arguments)
                        assert actual.shape == expected.shape and actual.dtype == expected.dtype
                        assert actual.flags.owndata
                        np.testing.assert_array_equal(actual.view(np.uint64), control.view(np.uint64))
                        # NumPy's NaN payload may differ from the local Mojo compiler.
                        np.testing.assert_array_equal(np.isnan(actual), np.isnan(expected))
                        valid = ~np.isnan(expected)
                        np.testing.assert_array_equal(actual[valid].view(np.uint64), expected[valid].view(np.uint64))
                        counts["array"] += 1
                for matrix, offset in ((np.array(-0.), np.array(1.)), (np.array([1., 3.]), np.ones(2)),
                                       (np.ones((2, 3)), np.ones(4)), (np.ones((2, 3)), np.ones((2, 3))),
                                       (np.ones((2, 3)), np.ones(1)), (np.ones(3), np.ones((2, 3)))):
                    bindings = {"A": matrix}
                    if producer != "diff":
                        bindings["offset"] = offset
                    try:
                        expected = eager(**bindings)
                    except ValueError as error:
                        try:
                            candidate(**bindings)
                        except ValueError as observed:
                            assert str(error) == str(observed)
                            counts["fallback diagnostic"] += 1
                        else:
                            raise AssertionError("expected a fallback diagnostic")
                    else:
                        np.testing.assert_array_equal(candidate(**bindings).view(np.uint64), expected.view(np.uint64))
                        counts["rebound array"] += 1
    print(dict(counts))


if __name__ == "__main__":
    with warnings.catch_warnings(), np.errstate(all="ignore"):
        warnings.simplefilter("ignore", RuntimeWarning)
        check(Path(sys.argv[1]).resolve())
