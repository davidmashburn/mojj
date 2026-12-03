# Typed array-axis trapezoids

`jj.numpy_trapezoid(y, axis=-1, dx=1.0)` and
`jj.scipy_integrate_trapezoid(y, axis=-1, dx=1.0)` share one evaluator. They accept an
owned Float64 `Noun` of rank 1 through 64 and integrate adjacent samples at
scalar Float64 spacing `dx` along one signed `Int` axis. `axis` remains positional
or named; `dx` is keyword-only. Defaults select the last axis and spacing 1.
The result removes that axis and owns its storage. Reducing a vector returns a
Float64 scalar.

Both names also accept `jj.numpy_trapezoid(y, axis=-1, x=x)` with keyword-only
`x: Noun`. This overload requires an owned, one-dimensional Float64 coordinate
vector whose length **exactly equals** the selected axis extent. All lanes share
that vector, including strided lanes. Coordinates are used in supplied order:
descending coordinates reverse the sign, repeated coordinates have zero spacing,
and nonmonotonic coordinates are not sorted. The `x` and `dx` overloads are
exclusive; supplying both is a compile-time error. The original two-argument
function values `(Noun, Int) raises -> Noun` remain available.

```mojo
import mojj as jj

var y = jj.Noun(List[Float64]([1., 3., -2., 4.])).with_shape([2, 2])
var rows = jj.numpy_trapezoid(y)                  # [2., 1.], shape [2]
var cols = jj.scipy_integrate_trapezoid(y, axis=0) # [-0.5, 3.5], shape [2]
var scaled = jj.numpy_trapezoid(y, 0, dx=-2.)     # [1., -7.], shape [2]
var x = jj.Noun(List[Float64]([3., 1.]))
var at_x = jj.numpy_trapezoid(y, x=x)             # [-4., -2.], shape [2]
```

Zero or one sample produces positive zero per surviving lane, even when the
single sample or `dx` is NaN or infinity. An empty frame produces an empty result:
shape `[2, 0, 3]` reduced along axis 1 becomes six zeros of shape `[2, 3]`,
while reduction along axis 2 has shape `[2, 0]`. Scalars, out-of-range axes,
other dtypes, malformed storage, ranks above 64, and products of nonzero
extents whose Float64 byte count overflows `Int` raise, including empty arrays.

Each panel is the separately rounded `dx * (y[i+1] + y[i]) / 2`. Contiguous lanes
use the existing NumPy-style pairwise sum; strided lanes accumulate in axis
order. This follows NumPy 2.5.5 and SciPy 1.18.0 on C-order owned arrays.
Adjacent-sample addition and spacing multiplication can overflow before halving:
`[max_float, max_float]` at unit spacing and `[1., 1.]` with `dx=max_float`
return positive infinity. Zero `dx` with an infinite adjacent sum produces NaN;
it does not bypass validation. A lane of signed-zero panels reduces to positive zero.
Cancellation, subnormal rounding and nonfinite propagation follow that
operation order. NaN sign and payload are unspecified. There is no finite
overflow recovery or more accurate integration promise. Panels are read on
demand; no full array of panels is allocated.

With coordinates, each panel instead evaluates the separately rounded
`(x[i+1] - x[i]) * (y[i+1] + y[i]) / 2` before the same reduction. Coordinate
subtraction may overflow before multiplication; repeated infinite coordinates
produce NaN spacing. A repeated finite coordinate does not bypass adjacent-sample
overflow (`0 * inf` yields NaN). Empty and singleton axes still produce positive
zero, even for nonfinite coordinates/samples, but both inputs are validated first.
An empty frame still requires the exact coordinate length. The coordinate pointer
borrows the input for the synchronous reduction; neither samples nor coordinates
are copied per lane, and no differences array is allocated.

Configurable spacing is available in typed calls. Phrase and Python `prepare`
forms retain unit spacing. Multidimensional or broadcastable `x`, scalar `x`,
implicit dtype conversion, simultaneous `x` and `dx`, `keepdims`, other dtypes
and spacing grammar are outside this slice. In particular, upstream sometimes
broadcasts a single interval from a length-two `x` across more samples; this API
rejects that mismatch. The existing
`jj.trapezoid(List[Float64], dx)` and
coordinate-list overloads retain their APIs and semantics.

## Offline checks

With the locked toolchain cached, run from the repository root:

```sh
pixi run --offline --locked mojo run --fp-mode contract=off -I src -I tests/numpy tests/numpy/trapezoid/replay.mojo
pixi run --offline --locked mojo run -I src -I tests/numpy tests/numpy/trapezoid/replay.mojo
pixi run --offline --locked package
pixi run --offline --locked mojo run --fp-mode contract=off -I build -I tests/numpy tests/numpy/trapezoid/replay.mojo
pixi run --offline --locked mojo run -I build -I tests/numpy tests/numpy/trapezoid/replay.mojo
```

The standard source and package NumPy replay runners discover this replay.
`fixtures.mojo` and `dx_fixtures.mojo` record pinned results, comparing finite values, infinities,
and zero signs exactly and NaNs by classification. It covers positive and
negative axes, empty extents and frames, high-rank strides, subnormals,
overflow, and cancellation across pairwise boundaries and long strided axes.
The 379 spacing fixtures include positive/negative values, both zeros, subnormal,
tiny/huge finite values, infinities and NaN. The handwritten replay adds ownership,
validation, shape-limit checks, and typed default-versus-explicit-1 and phrase
default regressions.
The existing scientific tests retain the list-API checks.

`coordinate_fixtures.mojo` adds 203 compact cases covering both public names,
descending/repeated/nonmonotonic and nonfinite coordinates, subtraction/addition/
product overflow ordering, signed zeros, subnormals, empty/singleton axes, empty
frames, and contiguous/interior/strided axes through rank 64. The handwritten
replay checks coordinate shape/dtype/storage/length rejection, aliasing, temporary
coordinate lifetime, output ownership, and the unchanged two-argument callbacks,
unit/dx, and phrase contracts. Replay needs no Python reference packages.

## Pinned differential

Use an existing environment containing exactly NumPy 2.5.5 and SciPy 1.18.0;
neither is a library dependency. Run its Python as `ORACLE_PYTHON` below:

```sh
"$ORACLE_PYTHON" tests/numpy/trapezoid/generate.py
"$ORACLE_PYTHON" tests/numpy/trapezoid/generate_dx.py
"$ORACLE_PYTHON" tests/numpy/trapezoid/dx_holdout.py --freeze /tmp/trapezoid-dx-reference.json.gz
pixi run --offline --locked mojo build -I src tests/numpy/trapezoid/differential.mojo -o /tmp/trapezoid-default
pixi run --offline --locked mojo build --fp-mode contract=off -I src tests/numpy/trapezoid/differential.mojo -o /tmp/trapezoid-strict
"$ORACLE_PYTHON" tests/numpy/trapezoid/holdout.py default=/tmp/trapezoid-default strict=/tmp/trapezoid-strict
"$ORACLE_PYTHON" tests/numpy/trapezoid/dx_holdout.py default=/tmp/trapezoid-default strict=/tmp/trapezoid-strict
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

For coordinates, freeze the complete 775-case corpus **before** changing the
evaluator; `--reference` consumes those frozen inputs and gates without
recomputing expected answers. Use the same four source/package and FP builds:

```sh
"$ORACLE_PYTHON" tests/numpy/trapezoid/coordinates_holdout.py --freeze /tmp/trapezoid-x-reference.json.gz
"$ORACLE_PYTHON" tests/numpy/trapezoid/coordinates_holdout.py --reference /tmp/trapezoid-x-reference.json.gz default=/tmp/trapezoid-default strict=/tmp/trapezoid-strict
```

The coordinate corpus uses seed `0xC004D2026`, exact-length shared vectors,
long axes across pairwise boundaries, raw binary64 values and random finite
data. Both references must agree before freezing. It preserves the same bit,
shape, NaN and exact-rounded-panel sum gates; it makes no error promise against
the unrounded mathematical integral. Regenerate the compact replay with
`coordinates_holdout.py --fixtures tests/numpy/trapezoid/coordinate_fixtures.mojo`.

The scalar-dx holdout contains 1,974 frozen cases using deterministic
seed `0xD07A4F2026`: 1,728 valid cases and 246 axis errors. It checks both public
names, omitted and explicit unit spacing, 18 spacing choices (including omitted),
pairwise boundaries, cancellation, axis layouts through rank 64, raw binary64
inputs and random finite arrays. Its finite-panel budget applies to the exact
sum of already-rounded `dx`-scaled panels; it makes no error promise against
the unrounded mathematical integral. `--freeze` records the complete inputs,
expected shapes/bits/errors, comparison rules, versions and corpus hash in gzip
JSON. Both NumPy and SciPy must agree before a case is accepted.
