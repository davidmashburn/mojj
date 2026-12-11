"""Generate an offline reducer replay using NumPy 2.5.5.

uv run --no-project --python 3.13 --with numpy==2.5.5 python tests/numpy/reductions/generate.py
"""
from pathlib import Path
import warnings

import numpy as np

assert np.__version__ == "2.5.5"


def bits(values):
    return "[" + ", ".join(f"0x{int(b):016x}" for b in np.ravel(values).view(np.uint64)) + "]"


# Patterns repeat in C order, keeping large and strided grouping cases compact.
cancellation = [1e16, 1., -1e16, 1., 3., -2., 0.125]
rounding = [1. + 2.**-52, 1. - 2.**-43, -1.001, -0.999, 1.01, 1./1.01]
subnormal = np.nextafter(0., 1.)
cases = [
    ("scalar", [-0.], (), [None, -2, -1, 0, 1]),
    ("empty_vector", [], (0,), [None, -1, 0, 1]),
    ("empty_interior", [], (2, 0, 3), [None, -3, 1, -1, 3]),
    ("cube", [2., -3., 7., 1., 0.5], (2, 3, 2), [None, -4, -3, -2, -1, 0, 1, 2, 3]),
    ("singleton_axes", cancellation, (1, 33, 1), [None, 1]),
    ("negative_zero", [-0., -0., -0., 1., 0., -2.], (2, 3), [None, 0, 1]),
    ("special", [np.inf, -np.inf, subnormal, 0.5, -1.e308, 2., np.nan, -0.], (2, 4), [None, 0, 1]),
    ("contiguous_rounding", rounding, (2, 257), [None, 1]),
    ("strided_rounding", rounding, (257, 2), [None, 0]),
    ("contiguous_pairwise", cancellation, (3, 8247), [None, 1]),
    ("strided_pairwise", cancellation, (8247, 3), [None, 0]),
]
lines = [
    '"""Generated with NumPy 2.5.5 by generate.py. Inputs repeat in C order."""',
    'from std.testing import assert_raises',
    'import mojj as jj',
    'from check_reduction import contract, outputs, repeated',
    '',
]
for label, pattern, shape, axes in cases:
    pattern = np.asarray(pattern, dtype=np.float64)
    array = np.resize(pattern, shape)
    lines.extend([f'def {label}() raises:', f'    var y = repeated({bits(pattern)}, {list(shape)})'])
    for axis in axes:
        for fun in (np.sum, np.mean, np.prod):
            op = 'numpy_' + fun.__name__
            word = 'numpy.' + fun.__name__
            phrase = word if axis is None else f'{word} axis {str(axis).replace("-", "_")}'
            args = 'y' if axis is None else f'y, {axis}'
            with warnings.catch_warnings(), np.errstate(all='ignore'):
                warnings.simplefilter('ignore', RuntimeWarning)
                try:
                    expected = fun(array, axis=axis)
                    kept = fun(array, axis=axis, keepdims=True)
                except np.exceptions.AxisError:
                    for call in (f'jj.{op}({args})', f'jj.{op}({args}, keepdims=True)', f'jj.Expr["{phrase}"].monad(y)'):
                        lines.extend(['    with assert_raises(contains="axis out of range"):', f'        _ = {call}'])
                    continue
            np.testing.assert_array_equal(expected.ravel().view(np.uint64), kept.ravel().view(np.uint64))
            lines.extend([
                f'    outputs["{phrase}"](',
                f'        y, jj.{op}({args}), jj.{op}({args}, keepdims=True),',
                f'        {bits(expected)}, {list(expected.shape)}, {list(kept.shape)},',
                '    )',
            ])
    lines.append('')
lines += ['def main() raises:', *(f'    {label}()' for label, *_ in cases), '    contract()']
Path(__file__).with_name('replay.mojo').write_text('\n'.join(lines) + '\n')
