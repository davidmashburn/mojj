# Typed array-axis trapezoids

`jj.numpy_trapezoid(y, axis=-1)` and
`jj.scipy_integrate_trapezoid(y, axis=-1)` share one evaluator. They accept an
owned Float64 `Noun` of rank 1 through 64 and integrate adjacent samples at
fixed spacing 1 along one signed `Int` axis. The default selects the last axis.
The result removes that axis and owns its storage. Reducing a vector returns a
Float64 scalar.

```mojo
import mojj as jj

var y = jj.Noun(List[Float64]([1., 3., -2., 4.])).with_shape([2, 2])
var rows = jj.numpy_trapezoid(y)                  # [2., 1.], shape [2]
var cols = jj.scipy_integrate_trapezoid(y, axis=0) # [-0.5, 3.5], shape [2]
```

Zero or one sample produces positive zero per surviving lane, even when the
single sample is NaN or infinity. An empty frame produces an empty result:
shape `[2, 0, 3]` reduced along axis 1 becomes six zeros of shape `[2, 3]`,
while reduction along axis 2 has shape `[2, 0]`. Scalars, out-of-range axes,
other dtypes, malformed storage, ranks above 64, and products of nonzero
extents whose Float64 byte count overflows `Int` raise, including empty arrays.

Each panel is the separately rounded `(y[i+1] + y[i]) / 2`. Contiguous lanes
use the existing NumPy-style pairwise sum; strided lanes accumulate in axis
order. This follows NumPy 2.5.5 and SciPy 1.18.0 on C-order owned arrays.
Adjacent-sample addition can overflow before halving: `[max_float, max_float]`
returns positive infinity. Cancellation and nonfinite propagation follow that
operation order. NaN sign and payload are unspecified. There is no finite
overflow recovery or more accurate integration promise. Panels are read on
demand; no full array of panels is allocated.

This slice provides typed calls only. Coordinates, broadcasting `x`, configurable
spacing, `keepdims`, other dtypes, phrase grammar, editor support, and Python
bindings are outside it. The existing `jj.trapezoid(List[Float64], dx)` and
coordinate-list overloads retain their APIs and semantics.

## Offline checks

With the locked toolchain cached, run from the repository root:

```sh
pixi run --offline --locked mojo run --fp-mode contract=off -I src -I tests/numpy tests/numpy/trapezoid/replay.mojo
pixi run --offline --locked package
pixi run --offline --locked mojo run --fp-mode contract=off -I build -I tests/numpy tests/numpy/trapezoid/replay.mojo
```

The standard source and package NumPy replay runners discover this replay.
`fixtures.mojo` records pinned results, comparing finite values, infinities,
and zero signs exactly and NaNs by classification. It covers positive and
negative axes, empty extents and frames, high-rank strides, subnormals,
overflow, and cancellation across pairwise boundaries and long strided axes.
The handwritten replay adds ownership, validation, and shape-limit checks.
The existing scientific tests retain the list-API checks.

## Pinned differential

Use an existing environment containing exactly NumPy 2.5.5 and SciPy 1.18.0;
neither is a library dependency. Run its Python as `ORACLE_PYTHON` below:

```sh
"$ORACLE_PYTHON" tests/numpy/trapezoid/generate.py
pixi run --offline --locked mojo build -I src tests/numpy/trapezoid/differential.mojo -o /tmp/trapezoid-default
pixi run --offline --locked mojo build --fp-mode contract=off -I src tests/numpy/trapezoid/differential.mojo -o /tmp/trapezoid-strict
"$ORACLE_PYTHON" tests/numpy/trapezoid/holdout.py default=/tmp/trapezoid-default strict=/tmp/trapezoid-strict
```

Repeat the builds with `-I build` for package coverage. The holdout checks
both public names against both references, including random binary64 values,
long C-order axes, and rank-64 layouts. It requires matching bits except for
NaN payloads. For bounded finite lanes it also checks the established sum
budget `4*gamma_n*sum(abs(rounded_panels)) + 2*n*min_subnormal`, where
`gamma_n = n*eps/(1-n*eps)`, against an exact rational sum of rounded panels.
It separately reports error against exact integration of the input samples;
finite representable sample-magnitude budgets use the same formula with the
sample count and `sum(abs(samples))`. Matching rounded reference semantics
does not imply an exact integral.
