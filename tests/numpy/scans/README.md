# NumPy legacy Float64 scans

The replay checks parsed `numpy.cumsum` and `numpy.cumprod` against the typed
Mojo functions `numpy_cumsum` and `numpy_cumprod`. With no axis, both operations scan flattened
C-order input. A signed axis preserves array shape. A scalar becomes a vector
of length one, and accepts axes 0 and -1. Each lane copies its first value,
then accumulates left to right. The [integral replay](../int_accumulation/replay.mojo)
checks wrapping Int64 prefixes and Bool inputs promoted to Int64.

Expected outputs come from NumPy 2.5.5's `cumsum` and `cumprod`. The checks
compare Float64 bits, including signed zero and infinity, and compare NaNs
by class. Invalid axes must raise even for empty arrays. Inputs cover scalars,
rank-one and rank-three arrays, empty axes, cancellation, underflow and
overflow. Warnings, dtype selection and output buffers are outside this API.

Regenerate the fixtures with
`uv run --no-project --python 3.13 --with numpy==2.5.5 python tests/numpy/scans/generate.py`.
The checked-in replay runs offline as part of `pixi run test-numpy` and
`pixi run package-numpy-smoke`.
