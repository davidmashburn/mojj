# Mojj from Python

This optional package runs ahead-of-time Mojo code in the calling Python
process. Call a named operation, prepare a verb over a vector, or prepare an array
sentence with named inputs.

```python
import mojj as jj

jj.square(-2.5)          # 6.25
jj.square([1, -2, 3])    # [1.0, 4.0, 9.0]
jj.mean([1, 2, 3, 4])    # 2.5
jj.mean([])             # nan

energy = jj.prepare("sum of square")
energy([3, 4])           # 25.0
energy([])               # 0.0

negative_squares = jj.prepare("minus of square")
negative_squares([3, 4]) # [-9.0, -16.0]
```

The native library specializes Mojj `Expr["*:"]` and `Expr["mean"]` at build time.
Importing and calling the installed package needs neither a compiler invocation
nor a child process. The Mojo-only library remains independently consumable.

## Prepare a verb over a vector

For a phrase and inputs accepted by both interfaces, Python's `jj.prepare`
and Mojo's compiled `Expr` must give the same result or evaluation error.
Python wraps the result in the types described below. A phrase available
only in Mojo falls outside this comparison.

`prepare(source)` parses an ASCII Mojj verb in process and returns a reusable
callable. Pass a flat sequence or rank-one native Float64 buffer to the callable
as its sole argument. A reduction returns a Python float. A vector-valued
phrase returns a fresh Float64 ndarray for ndarray input and a fresh list
of floats for other supported inputs.

```python
import numpy as np

values = np.array([3., 4.])
jj.prepare("minus of square")(values)  # array([ -9., -16.])
```

Prepared calls borrow aligned, contiguous Float64 buffers (including read-only
buffers) through a native CPython callable. Other layouts use aligned scratch
storage.

| Role | Supported forms |
|---|---|
| Unary operations | Square (`square` or `times reflex`), doubling (`double` or `plus reflex`), negation, tally, multiplication by one (`times`) and sign (`sign` or `*`) |
| Reduction | Sum (`plus insert`) and product (`times insert`) |
| Dyad in a hook or fork | Addition, subtraction, multiplication and division |
| Composition | Whole-result composition (`of` or `@:`), hooks and forks |

English words can have narrower meanings than their glyphs. For example,
`sum of sign` sums the signs of the inputs, while `sum of times` multiplies
each input by one before summing. Both `times insert` and `*/` give the product.
`sum divide tally` and `mean` both produce NaN on an empty vector. Preparation
checks the expression and infers its result rank from the parsed operators.
For example, `minus sum` subtracts the sum of the input from each element. A malformed
phrase or unsupported operand raises `ValueError` before the first call. Syntax and unsupported-operand
diagnostics report a zero-based byte offset. Runtime domain errors apply only
to the input that triggered them. The callable remains usable for another input.

## Prepare a scalar derivative

The postfix `derivative` modifier returns a composable scalar verb. Parenthesize
the operand to differentiate a whole composition.

```python
slope = jj.prepare("(square of sin) derivative")
slope(0.5)  # 2 * sin(0.5) * cos(0.5)
jj.prepare("square derivative of sin")(0.5)  # 2 * sin(0.5)
jj.prepare("numpy.tanh derivative")(0.5)     # 1 - tanh(0.5)**2
```

Prepared verb phrases containing `derivative` take a numeric scalar or rank-zero
Float64 buffer and return a Python float. They reject vectors, including
one-element vectors. Construction uses the native parser's bounded symbolic
sum, product, and chain rules; it does not approximate derivatives numerically.
See [the supported scalar rules](../docs/SYNTAX.md). Unsupported leaves fail
during preparation. Large expansions can hit the prepared instruction budget
before the syntax-node limit. Named array sentences do not accept this scalar
modifier.

## Prepare an array sentence

Pass native-endian ndarrays as keyword arguments, using the names from the
Mojj source. Data bindings accept Float64. A direct index binding for
`numpy.take` accepts Int64. Prepare once and reuse the callable with
different values or shapes.

```python
import mojj as jj
import numpy as np

rows = jj.prepare("numpy.sum axis 1 numpy.diff axis 1 A numpy.add offset")
A = np.array([[1., 2., 4.], [3., 5., 8.]])
offset = np.array([10., 20., 30.])
rows(A=A, offset=offset)        # array([23., 25.])
jj.prepare("numpy.sum A")(A=A)  # array(23.), shape ()
```

The expression adds the offset to each row, takes adjacent differences across
columns, and sums each resulting row. The native Mojj parser handles grouping
and evaluation order. `numpy.add`, `numpy.subtract`, `numpy.multiply`, and `numpy.divide` use trailing-axis broadcasting.
Within a sentence, `numpy.add`, `numpy.subtract` and `numpy.multiply` accept
one computed Bool and one Int64 noun in either order. They return Int64
with wrapping arithmetic, using zero for false and one for true. For example,
`(numpy.signbit A) numpy.multiply (numpy.argsort B)` masks the integer indices.
With two masks, `numpy.add` returns their logical OR and `numpy.multiply`
returns their logical AND. Boolean subtraction and mixed Float64 operands
raise dtype errors. `numpy.diff numpy.signbit A` returns a Boolean array
marking sign-bit changes along the last axis. To count these changes by
row in a matrix, use `numpy.sum axis 1 numpy.diff numpy.signbit A`.
Named data bindings still require Float64 ndarrays. Bool or Int64 inputs
cannot be bound directly. Native Mojo and compiled `Expr` callers can supply
Bool/Int64 nouns directly.
`numpy.floor`, `numpy.ceil` and `numpy.trunc` also preserve computed
Bool and Int64 values, shapes and dtypes. For example,
`numpy.floor numpy.argsort A` returns the integer indices unchanged.
`numpy.negative`, `numpy.square`, `numpy.sign` and `numpy.absolute` accept
computed Int64 nouns. They preserve shape and dtype and wrap on overflow.
For example, `numpy.negative numpy.argsort A` negates the integer indices.
Only `numpy.absolute` among these four also accepts Bool. It copies the values.
`numpy.real` and `numpy.nan_to_num` preserve computed Bool and Int64
values. `numpy.imag` returns zeros of the same shape and dtype.
`numpy.positive` and `numpy.conjugate` copy Int64 values. Neither accepts
Bool. NumPy rejects Boolean positive and returns Int8 for Boolean
conjugation, outside Mojj's dtype set.
`numpy.rint` still requires Float64.
`numpy.diff` takes first differences along the last axis by default.
`numpy.sort` and `numpy.argsort` stable-sort along the last axis by default.
Each accepts one signed axis from −2 through 1. `numpy.sort` returns Float64.
`numpy.argsort` returns Int64. On a scalar, `numpy.argsort` returns the index
zero and `numpy.sort` without an explicit axis is invalid.
`numpy.average` averages every element when no axis is written; it does not
default to the last axis. An empty reduced lane raises an error, while a
whole-array average of an empty vector is NaN. `A numpy.average B` uses `B` as
weights, and an axis selects that lane.
`A numpy.convolve B` is full-mode convolution of two nonempty Float64 vectors.
`A numpy.correlate B` is valid-mode correlation of two nonempty Float64 vectors.
`A matmul B` multiplies two Float64 matrices.
`A solve B` solves the square Float64 system `A x = B`.
`A numpy.searchsorted B` returns Int64 insertion indices for side LEFT.
`A numpy.take B` gathers from flattened C-order Float64 data using native-endian
Int64 indices. Direct index bindings must be Int64 ndarrays; other named inputs
remain Float64. Data and indices accept rank zero through two, and the owned
Float64 result has the index shape. Negative indices count from the end;
out-of-bounds indices raise `ValueError`. Indices are read exactly, including
values beyond 2**53. Noncontiguous or unaligned inputs use aligned C-order
scratch storage. Axis and mode operands are not supported by preparation.
A complete direct-name take borrows these normalized buffers during gather,
using the same checked kernel as owned take and returning an owned result.
Computed indices such as `A numpy.take numpy.argsort B` use their producer's
input contract (`B` remains Float64). A name used as both Float64 data and
direct Int64 indices is rejected during preparation.
`A numpy.take_along_axis B` gathers along the last axis with native-endian Int64
indices. Use `A numpy.take_along_axis axis 0 B` to gather down columns.
Data and indices must have the same rank (one or two). The result is an owned
Float64 array with the index length on the selected axis and the broadcast
size on each other axis. Direct index bindings must be Int64 ndarrays; computed Int64 producers
such as `numpy.argsort` keep their input contract. Out-of-bounds indices raise
`ValueError`. Mode and flatten operands are not supported by preparation.
A complete direct-name sentence borrows the normalized Float64 data and Int64
indices, using the same broadcast layout and checked gather as owned execution.
Noncontiguous or unaligned inputs still need aligned C-order scratch storage,
and the native result is copied into an independently owned ndarray.
`numpy.gradient A` is the first derivative of a Float64 vector with spacing 1 and edge order 1.
`scipy.special.logsumexp` reduces every element when no axis is written, and an
empty lane is negative infinity.
`scipy.special.softmax` normalizes every element when no axis is written, keeps
its shape, and rejects an empty reduction axis.
`scipy.special.log_softmax` normalizes every element in log space when no axis
is written, keeps its shape, and rejects an empty reduction axis.
`numpy.flip` reverses every axis by default. `numpy.flip axis k` reverses
one signed axis from −2 through 1.
`numpy.flipud A` reverses the first axis.
`numpy.fliplr A` reverses the second axis.
`numpy.transpose A` reverses the axis order.
`diagonal A` returns the main diagonal of a rank-2 array.
`scipy.integrate.simpson` integrates the last Float64 axis at spacing 1, and an
axis selects that lane.
`scipy.integrate.cumulative_trapezoid` integrates the last Float64 axis at spacing 1
and shortens that axis by one, and an axis selects that lane.
`numpy.trapezoid A` and `scipy.integrate.trapezoid A` integrate a Float64 vector or
matrix at unit spacing. Both default to the last axis. For example,
`numpy.trapezoid axis 0 A` integrates down each matrix column and returns a
vector. Zero or one sample along the selected axis gives positive zero.

Preparation uses the same exact qualified vocabulary as native phrase literals.
For example:

```python
columns = jj.prepare("numpy.sum axis 0 A")
entropy = jj.prepare("(numpy.sum of scipy.special.entr) A")
rms = jj.prepare("(numpy.sqrt of numpy.mean of numpy.square) A")
columns(A=np.array([[1., 2., 3.], [4., 5., 6.]]))  # array([5., 7., 9.])
entropy(A=np.array([0.125, 0.25, 0.625]))
rms(A=np.array([3., 4.]))  # array(3.53553391)
```

Read `of` from right to left. For root mean square, square the values,
take their mean, then take the square root. Composing elementwise words
with `numpy.sum` or `numpy.mean` preserves the reduction order and axis
rules of the nested calls. For example, `(numpy.mean of numpy.square) A`
and `numpy.mean numpy.square A` give the same mean square.

For Float64 vectors and matrices, an axis-free `numpy.sum` or `numpy.mean`
can read the results of `numpy.square`, `numpy.absolute` or
`scipy.special.entr` directly in the native pairwise loop. Both spellings
above qualify. If different NaN signs or payloads could affect the answer,
Mojj repeats the calculation with separate calls. That case can be slower.

These phrases use named Float64 NumPy inputs. All 121 scientific phrase words
use their [mapped public paths](../docs/inventory/qualified-words.csv), with
underscores retained inside identifiers such as `numpy.count_nonzero`.
Unknown words and invented path segments fail at their source byte. Qualified
names do not load host package vocabularies. Native Mojo and Python API symbols
retain their names, and typed-only Mojo exports remain outside phrase lookup.
Flat phrase spellings are ordinary unregistered identifiers and may be used as
input names, for example `numpy.sum numpy_sum`.

`numpy.sum`, `numpy.mean`, and `numpy.prod` reduce all elements by default.
An empty sum is zero, an empty mean is NaN, and an empty product is one.
Sum and product also accept computed Bool and Int64 arrays. For example,
`jj.prepare("numpy.sum axis 1 numpy.signbit A")(A=A)` returns Int64 counts
of set sign bits per row of a Float64 matrix. The corresponding `numpy.cumsum`
gives the running counts along each row. Sums and products, including scans
and their NaN-skipping reductions, accumulate Bool as zeros and ones and
wrap Int64 results modulo 2⁶⁴.
Named input arrays still require Float64.
`numpy.cumsum` and `numpy.cumprod` accumulate in flattened C order by default.
Each of these operations accepts one integer axis, including a negative axis
spelled with J's underscore (for example `axis _1`). On scalar inputs, an
explicit axis is invalid for mean, variance and standard deviation.
`numpy.var` and `numpy.std` use the population convention. `numpy.min` and
`numpy.max` accept an optional axis and reject an empty reduced dimension.
`numpy.nanmin` and `numpy.nanmax` skip NaNs and include both infinities.
`numpy.nansum` and `numpy.nanmean` preserve the sum and mean reduction order.
Each NaN contributes positive zero to the sum and is excluded from the mean's
count. `numpy.nanprod` multiplies the non-NaN values. On an empty or all-NaN
lane, the sum is positive zero, the product is one and the mean is quiet NaN.
`numpy.ptp` returns
peak-to-peak range with NaN propagation and rejects an empty reduced dimension.
Sum and product accept
axes 0 and _1.
`numpy.all` and `numpy.any` return Boolean results. `numpy.count_nonzero`
returns an Int64 count. All three accept Float64 inputs and computed Bool
or Int64 values. `numpy.argmax` and `numpy.argmin` return Int64 indices for
the same inputs, choosing the first occurrence. For example,
`numpy.argmax axis _1 numpy.signbit A` finds each row’s first negative
sign, returning zero if the mask is all false. `numpy.argmax axis _1
numpy.argsort A` finds the position of each row’s last column in its sorted
order. Each of these five reductions accepts one axis from −2 through 1. `numpy.isfinite`,
`numpy.isinf`, `numpy.isnan`, `numpy.signbit`, `numpy.isposinf`,
`numpy.isneginf`, and `numpy.logical_not` keep the input shape and return
Boolean values. On prepared Float64 inputs, `numpy.logical_not` is true for both
signed zeros and false for every other value, including NaNs and infinities.
Use `of` to reduce any of those seven predicate masks with `numpy.all`,
`numpy.any`, `numpy.count_nonzero`, `numpy.argmin`, `numpy.argmax`,
`numpy.sum`, `numpy.prod`, `numpy.nansum` or `numpy.nanprod`. For example,
`(numpy.sum axis _1 of numpy.isnan) A` counts NaNs per row. Applying
`numpy.nansum` to that mask gives the same result because the mask itself
contains no NaNs. In `numpy.argmax axis 0 of numpy.signbit A`, an all-false
column returns index zero. Reducing an empty axis with either index word
raises. A single axis from −2 through 1 may be specified, subject to input
rank. `numpy.any of numpy.sqrt`, `numpy.mean of numpy.isnan`, and
`numpy.nanmean of numpy.signbit` are outside the supported compositions.

The elementwise words `numpy.expm1`, `numpy.log1p`, `numpy.log10`, `numpy.log2`, `numpy.exp`, `numpy.exp2`, `numpy.log`,
`numpy.sqrt`, `numpy.square`, `numpy.absolute`, `numpy.acosh`, `numpy.angle`, `numpy.arccos`, `numpy.arcsin`, `numpy.arctan`, `numpy.asinh`, `numpy.atanh`, `numpy.sin`, `numpy.sinc`, `numpy.sinh`, `numpy.spacing`, `numpy.cos`, `numpy.cosh`, `numpy.deg2rad`, `numpy.tan`, `numpy.tanh`,
`numpy.sign`, `numpy.ceil`, `numpy.conjugate`, `numpy.floor`, `numpy.imag`, `numpy.nan_to_num`, `numpy.trunc`, `numpy.negative`, `numpy.positive`, `numpy.rad2deg`, `numpy.real`, `numpy.reciprocal`, `numpy.rint`, `numpy.cbrt`, and `scipy.special.expit` preserve the input shape. The same
applies to `scipy.special.erf`, `scipy.special.erfc`, `scipy.special.entr`,
`scipy.special.exprel`, `numpy.i0`, `scipy.special.i0`, `scipy.special.i0e`, `scipy.special.i1`, `scipy.special.i1e`, `scipy.special.cbrt`, `scipy.special.log1p`, `scipy.special.log_expit`, `scipy.special.logit`, `scipy.special.ndtr`, and `scipy.special.softplus`. Dyadic preparation supports `scipy.special.rel_entr`, `scipy.special.xlog1py`, `scipy.special.xlogy`, `numpy.maximum`, `numpy.minimum`, `numpy.copysign`, `numpy.arctan2`, `numpy.hypot`, `numpy.logaddexp`, `numpy.nextafter`, `numpy.fmod`, `numpy.heaviside`, and `numpy.power` between two named inputs. For example,
`jj.prepare("numpy.sqrt numpy.absolute A")(A=A)` takes the square root of
each magnitude. The compiled expit kernel runs without a Python SciPy dependency.
`jj.prepare("scipy.special.exprel A")(A=A)` also runs without SciPy;
its [Float64 contract](../tests/scipy/exprel/README.md) includes the tiny-input unity band and positive overflow cutoff.
`jj.prepare("scipy.special.softplus A")(A=A)` computes stable `log(1 + exp(A))`,
including subnormal negative tails, without SciPy at runtime. See its
[Float64 contract and offline replay](../tests/scipy/softplus/README.md).
Either `jj.prepare("numpy.i0 A")(A=A)` or `jj.prepare("scipy.special.i0 A")(A=A)`
computes the modified Bessel function of order zero. Both return positive
infinity at 710 and quiet NaN at either infinity, matching NumPy 2.5.5 and
SciPy 1.18.0. See the [I0 contract and replay](../tests/scipy/i0/README.md).

`jj.prepare("scipy.special.i0e A")(A=A)` computes the exponentially scaled
modified Bessel I0 directly, without SciPy at runtime. Both signed zeros
produce one, both infinities produce positive zero, and NaNs remain NaNs.
See the [Float64 contract and offline replay](../tests/scipy/i0e/README.md).
`jj.prepare("scipy.special.i1 A")(A=A)` computes the modified Bessel function
of order one. Both signed zeros produce positive zero, overflow follows SciPy
1.18.0, and either input infinity yields quiet NaN. See the
[I1 contract and replay](../tests/scipy/i1/README.md).

`jj.prepare("scipy.special.i1e A")(A=A)` computes the exponentially scaled
modified Bessel I1. Both signed zeros produce positive zero. Each infinity
produces a zero with its own sign. The smallest positive subnormal maps to
itself. See the [I1e accuracy contract and replay](../tests/scipy/i1e/README.md).

`jj.prepare("scipy.special.logit A")(A=A)` computes Float64 log odds without SciPy
at runtime. Both signed zeros map to negative infinity, one maps to positive
infinity, and one half maps to positive zero. Values outside [0, 1] and NaNs
produce NaNs. See the [Float64 contract and offline replay](../tests/scipy/logit/README.md)
for the central formula and separate mathematical/SciPy accuracy gates.
`numpy.sign` keeps the sign bit of a zero. NumPy 2.5 returns positive zero for a negative zero.

For a sum, mean, or product along either matrix axis, preparation recognizes a
trailing-vector addition, a first difference along the reduction axis, or both
producers together. The reducer reads these values as it traverses each row or
column, avoiding the addition and difference result arrays. Each call checks
the bound operands. Other ranks, broadcasts, and crossed axes use the ordinary
operations. [Installed comparison](../tests/perf/fusion-research/prepared-axis/README.md)

Inputs may be rank zero, one, or two. NumPy supplies the array storage and
Mojj evaluates the operations in Mojo. Read-only and strided views are
accepted. Direct and prepared calls reject NumPy `MaskedArray` inputs,
including arrays with an all-false mask and memoryviews backed by them.
The buffer protocol would expose the underlying values without their mask.
Choose a missing-value policy first. For example, use `a.filled(0.)` to
replace masked entries by zero or `a.compressed()` to keep only the visible
entries as a vector.

When the entire sentence is a recognized axis reduction over named
inputs, the reducer borrows their aligned C-order buffers for that call. An
unaligned or non-C-contiguous view first needs a layout conversion. Empty
matrices, incompatible operand shapes, and reductions that produce a NaN
use the ordinary operations on owned input copies.
[Axis input-copy measurements](../tests/perf/fusion-research/prepared-borrow/README.md)

A complete `A numpy.take B` or `A numpy.take_along_axis [axis k] B` sentence
borrows its normalized inputs; brackets here denote the optional axis operand.
Composed takes, including computed data or `numpy.argsort` indices, and other
sentences outside these paths materialize their input nouns.

The result is copied
into a fresh ndarray: Float64 for Float64 arithmetic, Boolean for predicates and truth
reductions, and Int64 for index and count reductions and supported integer
arithmetic, including scalar and empty
results. Invalid
or missing bindings raise `TypeError`; invalid rank, axis, and incompatible
broadcast dimensions raise `ValueError`. The installed-package tests replay
the rank-zero through rank-two NumPy fixtures and compare the unary results
with NumPy and, when available, SciPy.

## Local installation

Build from the **complete source checkout** using its pinned Pixi environment.
The optional Python build uses a C compiler, CPython headers, `uv`, setuptools and wheel; it does not add Python
packaging dependencies to the pure Mojo library. With `uv` installed, run from
the repository root:

```sh
pixi run uv pip install --reinstall --no-cache --python .pixi/envs/default/bin/python ./python
pixi run python3 -c 'import mojj as jj; print(jj.square([1, -2, 3]))'
```

The build checks the Mojo version against `pixi.toml`, compiles one platform
library, and installs it alongside the Python modules. Reinstall after changing
the Mojo sources. Building uses the package index for build dependencies unless
those dependencies are already cached. Import and evaluation use no network.

This is a **local Pixi-runtime installation**, not a standalone wheel release.
Keep the build environment at its original location by default. Darwin
builds load the bridge relative to the package and use an `@rpath` install
name. The Mojo toolchain supplies the runtime rpath.

On macOS you can instead point a fresh process at the `lib` directory of a
separate, trusted installation of the same Mojo build. Use an absolute path.

```sh
MOJJ_RUNTIME_DIR=/absolute/path/to/.pixi/envs/default/lib python -c 'import mojj as jj; print(jj.square(3))'
```

Before loading the bridge, Mojj checks all three runtime images against
SHA-256 digests recorded at build time and loads them in dependency order.
An empty, relative, missing or mismatched setting raises `ImportError`.
Only set this for a directory you control and keep unchanged while in use.
The check catches installation mismatches. It cannot isolate other native
code in the process or switch an already loaded runtime. Linux continues to
use the toolchain's library paths and ignores this setting.

On macOS the bridge build treats linker warnings as errors. Setting
`MACOSX_DEPLOYMENT_TARGET` alone can otherwise label a bridge built from
newer Mojo objects as compatible with an older system. The prepared
extension targets the bridge's linked minimum. The build reads both
deployment versions with `otool -l` and records the higher minimum in the
wheel. Python checks it before loading native code. For example, a wheel
tagged `macosx_27_0_arm64` can contain a bridge requiring 27.2. An installer
may accept that wheel on 27.0 or 27.1, but import raises `ImportError`.
The check covers these two images only. The external runtime and earlier
macOS releases still need separate validation. Do not publish these wheels
as portable distributions or bundle runtime files without checking the
dependency closure, deployment target and redistribution terms.

Direct source imports are unsupported: `python/src/mojj` does not contain the
compiled library. A missing library, missing runtime, missing ABI symbol or
incompatible ABI version produces `ImportError` with a loader diagnostic.

## Input and result contract

| Input | `square` result | `mean` result |
| --- | --- | --- |
| Built-in `int` or `float` | `float` | `float` |
| Flat list or tuple of built-in numbers | Fresh list of floats | `float` |
| Native Float64 rank-zero buffer | `float` | `float` |
| Native Float64 rank-one buffer | Fresh list of floats | `float` |
| Native Float64 rank-one NumPy ndarray | Fresh Float64 ndarray | `float` |

NumPy is optional. If present, this accepts sliced, reversed, broadcast,
read-only, empty and unaligned native Float64 arrays. Other buffer exporters
such as `array('d')`, `memoryview` and ctypes double arrays produce lists for
rank-one input. Passing a `memoryview` of an ndarray also produces a list.

Mojj uses ndarray storage directly. For example, an ndarray subclass can
override `np.square` with `__array_ufunc__` or `np.mean` with
`__array_function__`. The direct, prepared and named Mojj versions
of these operations bypass those overrides. Their vector results are
ordinary ndarrays. Resolve units, labels or other subclass semantics
before passing the underlying values. Masked arrays are rejected, as
described above. Object arrays are also rejected, even when their
elements implement Python arithmetic or numeric conversions.

For a [scalar root search](../tests/trials/root-callback/README.md),
SciPy owns the solver and its result. A Python callback can evaluate a
prepared Mojj derivative, propagate a Python exception to the caller and
reuse that same derivative on a new bracket.

Prepared calls pin borrowed buffers until the synchronous native call
returns. Named operations and copy-based inputs use aligned storage in logical
element order, following signed and zero byte strides. Results are independently
owned. The binding retains the GIL. Callers must prevent concurrent native writes
to the input for the duration of the call. Free-threaded Python is
not a supported execution mode for this slice.

The contract intentionally rejects bool, nested/ragged sequences, nonnumeric
values, integers that cannot round-trip exactly through Float64, higher-rank
buffers, non-native byte order, Float32, integer, complex, object, structured and
indirect buffers. There is no implicit array flattening or dtype promotion.
Invalid types/dtypes raise `TypeError`; unsupported shape/domain raises
`ValueError`; size or integer-conversion overflow raises `OverflowError`;
unexpected native failures raise `RuntimeError`.

Float64 signed zero, NaN and infinity follow Mojj's current semantics. The empty
mean is NaN. Mean uses Mojj's right-fold sum, so rounding order can differ from
NumPy or other reduction implementations. Finite input can overflow to infinity.
For prepared sums and means, the planner recognizes the reduction alone or
composed with square or negation. It selects a compiled Mojo fold that reads the
input once in reverse order. A standalone tally reads the length.
Chains of square and negation write into the result buffer. Each pair of
operations takes one traversal, with later pairs updating the same buffer.
Other phrases, including vector-valued hooks and forks, use the whole-array
evaluator and may allocate intermediate arrays.

## Repeatable installed-package checks

```sh
pixi run test-python
```

This builds a wheel, installs into a temporary directory, and runs the suite
from outside the checkout with isolated Python and site packages disabled.
NumPy is absent from that run, and process-launch functions are disabled before
importing Mojj and throughout all evaluation checks. The temporary installation
is removed afterward; the existing Python environment is not mutated.

To also test a Python interpreter that already has NumPy (SciPy may be absent):

```sh
pixi run python3 python/test_installed.py --numpy-python /path/to/numpy-env/bin/python
```

`pixi run test-python-reference` tests one wheel in three environments. The first
has no site packages, the second has NumPy 2.5.5, and the third adds SciPy 1.18.0.

Checks cover scalar/list/tuple results, empty and singleton inputs, positive and
negative strides, read-only buffers, special floats, integer conversion, output
ownership after mutation and garbage collection, invalid types and shapes, ABI
wire values, capacity/count overflow, null/alignment failures, bounded caller
error storage, unchanged output on validation failure, recovery after failure,
loader diagnostics and repeated in-process calls. NumPy adds rank-zero,
broadcast, unaligned, wrong-dtype/endian/rank and ndarray ownership checks.

### Comparing Python with compiled Mojo

The tests compile Mojo expressions separately and replay the same inputs
through the installed wheel. They check result shape, element order, values
and evaluation errors. Float64 comparisons use the underlying bits so a
changed zero sign or NaN payload is visible. Named arrays must also match
the compiled result's dtype.

- `pixi run test-python` compares 34 phrases on eight vectors and six
  derivatives on four scalars, for 296 cases. These include `times`, `sign`,
  `*`, hooks, forks, reductions and chains of square and negation.
- `pixi run test-python-reference` adds 456 named-array cases in each NumPy
  environment. They cover all 121 shared qualified words, including both
  forms of `numpy.average`, plus `diagonal`, `matmul` and `solve`. Cases
  include scalar and empty arrays, axes, broadcasting, mean compositions and
  invalid indices.

The runner checks the [word inventory](../docs/inventory/qualified-words.csv)
against the scientific phrase registry and requires a successful example
for each shared argument count. The 13 typed-only entries have no phrase
form. These examples cannot cover every composition or input bit pattern.

### Earlier platform checks

Before the expanded comparisons, the wheel built with Mojo 1.1.0 passed
all three configurations on an M4 Mac and in an emulated x86-64 Linux
guest. Both used CPython 3.15.2 for the dependency-free run and CPython
3.13 for the reference runs. Other Python minors, threaded calls, actual
memory exhaustion and malformed or indirect exporters remain unverified.

The earlier suite also passed on the hosted Ubuntu 24.04 x86-64 runner
at revision `4d1137b`. Of 152 tests, 30 ran with site packages disabled, 136
with NumPy 2.5.5, and all 152 with NumPy and SciPy 1.18.0. All three runs used
the same locally built wheel from outside the checkout. On Linux the stable-ABI
extension uses `$ORIGIN` to find the adjacent `libmojj_python.so`. The build's
Pixi runtime was present throughout. Moving the wheel to a machine without
that runtime remains unverified. [Linux wheel job](https://github.com/davidmashburn/mojj/actions/runs/48657279859/job/149548420429)

## Private ABI

`native.mojo` exports ABI version 5, scalar and vector forms of square and mean,
and functions for preparing, inspecting the result form of, and running a phrase.
The preparation function writes the validated program into caller-owned storage. The Python callable
retains its immutable bytes for the lifetime of the callable. Scientific
instruction bytes are private to the build that prepared the callable. C-compatible
optional Mojo pointers represent nullable C double/byte pointers. Counts and capacities are signed native index
integers; statuses are Int32 and the version is UInt32. The wrapper declares
these widths explicitly and checks the ABI version at import.

Scalar and vector evaluation take caller-owned output and bounded diagnostic storage. Vector
calls also take input count and output capacity. Counts, byte-count overflow,
capacity, null pointers, Float64 alignment and address-range overflow are checked
before access. Zero-length square accepts null input/output. Zero-length mean
requires one output slot. Diagnostics may be null when capacity is zero; they
are NUL-terminated and truncated when storage is available. Diagnostic storage
must be disjoint from input/output. Native callers remain responsible for the
actual allocation lengths and valid memory behind non-null addresses.

Prepared vector calls require disjoint input and output storage. Compiled map
kernels write directly into that output. The whole-array evaluator copies its
completed vector into the caller’s buffer.
For scientific sentences the caller supplies input views and a result descriptor.
On success the descriptor retains a native noun and exposes its shape, storage
code, and data until the caller releases its owner exactly once. Storage is 0
for Float64, 1 for Boolean, and 2 for Int64. Python copies the data and
releases that owner even if allocating the ndarray raises.
Mojo errors are caught inside the export. Status values are `OK=0`, `INVALID_ARGUMENT=1`,
`SIZE_OVERFLOW=2`, `DOMAIN_ERROR=3`, `NATIVE_ERROR=4`; the Python tests independently
check these wire values and exception translation.
