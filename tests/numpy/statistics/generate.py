"""Regenerate the small Python-free replay against NumPy 2.5.5."""
from pathlib import Path
import warnings

import numpy as np

assert np.__version__ == "2.5.5"


def bits(values):
    return "[" + ", ".join(f"0x{b:016x}" for b in np.ravel(values).view(np.uint64)) + "]"


def mojo_int(i):
    return "Int.MIN" if i == -(2**63) else "Int.MAX" if i == 2**63 - 1 else str(i)


near = np.array([1.0, 1.0 + 2**-52, 1.0 - 2**-52, 1.0 + 2**-51])
snan = np.uint64(0x7FF0000000000023).view(np.float64)
boundary = [-1.13, 1.0 / 3, 1.001, 2.4, -0.125, 7.07, -2.23]
cases = [
    ("negative_zero", [-0.], (), [(None, 0), (None, 1)]),
    ("negative_infinity", [-np.inf], (), [(None, 0)]),
    ("signaling_nan", [snan, 2., 1., 4.], (2, 2), [(None, 0), (0, -1), (1, 1)]),
    ("empty", [], (2, 0, 3), [(None, 0), (1, 0), (1, -1), (1, -(2**63)), (-1, 0)]),
    ("near_constant", near, (2, 3, 5), [(None, 0), (-2, 1), (0, -2), (2, 0)]),
    ("overflowing_mean", [np.finfo(np.float64).max], (2,), [(None, 0), (0, 3)]),
    ("overflowing_square", [-1e308, 1e308], (2,), [(0, 0)]),
    ("subnormal", [0., 2**-535, -2**-535, np.nextafter(0., 1.)], (4,), [(0, 0)]),
    ("degrees", [2., 4.], (2,), [(0, n) for n in (1, 2, 7, -2, -(2**63), 2-2**63+1, 2**63-1)]),
    ("constant", [3.], (2,), [(0, 3)]),
    ("strided", boundary, (257, 2), [(0, 1)]),
    ("contiguous", boundary, (2, 257), [(-1, 1)]),
    ("long_axis", boundary, (1, 16433, 1), [(1, 0), (None, 0)]),
]
lines = [
    '"""Generated with NumPy 2.5.5 by generate.py."""',
    'from checks import contract, outputs, repeated',
    '',
]
with warnings.catch_warnings(), np.errstate(all="ignore"):
    warnings.simplefilter("ignore", RuntimeWarning)
    for label, pattern, shape, params in cases:
        inputs = np.asarray(pattern, dtype=np.float64)
        a = np.resize(inputs, shape)
        lines.extend([f'def {label}() raises:', f'    var a = repeated({bits(inputs)}, {list(shape)})'])
        for axis, ddof in params:
            v, s = [f(a, axis=axis, ddof=ddof) for f in (np.var, np.std)]
            kept = np.var(a, axis=axis, ddof=ddof, keepdims=True)
            np.testing.assert_array_equal(v.ravel().view(np.uint64), kept.ravel().view(np.uint64))
            lines.extend([
                f'    outputs("{label}({axis}, {ddof})", a, {axis}, {mojo_int(ddof)},',
                f'        {bits(v)}, {bits(s)}, {list(v.shape)}, {list(kept.shape)})',
            ])
        lines.append('')
lines.extend(['def main() raises:', '    contract()', *(f'    {name}()' for name, *_ in cases)])
Path(__file__).with_name('replay.mojo').write_text('\n'.join(lines) + '\n')
