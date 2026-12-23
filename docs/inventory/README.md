# NumPy and SciPy in Mojj

Import the nine original ports with `import mojj as jj`. The scalar operators work inside inspectable expressions. For example, `jj.evaluate[jj.Mean[jj.Map[jj.Expit]]](samples)` computes the mean logistic response of a Float64 vector. The other six functions take ordinary Mojo values directly.

| Fit | Upstream function | Mojj call | Supported contract |
| --- | --- | --- | --- |
| Great | numpy.expm1 | `jj.Expm1.apply(x)` | Float64 exponential minus one, including values near zero |
| Great | numpy.log1p | `jj.Log1p.apply(x)` | Float64 natural log of one plus x, including values near zero |
| Great | scipy.special.expit | `jj.Expit.apply(x)` | Float64 logistic sigmoid |
| Middle | numpy.diff | `jj.diff(y)` | First differences of a Float64 vector |
| Middle | scipy.integrate.trapezoid | `jj.trapezoid(y, dx=1.0)`, `jj.trapezoid(y, x)` | Scalar integral from uniform spacing or one Float64 coordinate per sample |
| Middle | scipy.integrate.cumulative_trapezoid | `jj.cumulative_trapezoid(y, x, initial=0.0)` | Accepts coordinates or uniform spacing. Omit initial for one partial integral per interval. Empty input raises. |
| Terrible | numpy.packbits | `jj.packbits(bits)` | Int vector to UInt8 vector, nonzero means one, MSB first, final byte zero-padded |
| Terrible | numpy.unpackbits | `jj.unpackbits(data)` | UInt8 vector to eight UInt8 bits per byte, MSB first, including padding |
| Terrible | numpy.binary_repr | `jj.binary_repr(value)` | Machine Int to unpadded signed binary text |

The fit measures how naturally the operation composes in Mojj. A unary real kernel can plug directly into `Map`. Differences and integration need access to neighboring samples. Packing and formatting work as standalone Mojo utilities. The integration helpers take either a spacing or a coordinate vector as their second argument. Repeated and decreasing coordinates are processed in the supplied order.

Monadic and elementwise scalar equivalences checked in primitive-basis trials: [scalar-derivations.mojj](../../tests/trials/primitive-basis/scalar-derivations.mojj) ([inventory census](../../tests/trials/primitive-basis/inventory.md)).

## Native array words

Authored phrases use the exact qualified vocabulary in
[qualified-words.csv](qualified-words.csv). Native Mojo symbols retain their
underscores; for example, `numpy.sum A` calls the phrase operation while
`jj.numpy_sum(a)` calls the typed API. The CSV and its
[original audit](qualified-words.md) preserve the pre-conversion census.
The current conversion is checked by
[check_qualified_words.py](../../tests/check_qualified_words.py).

| Upstream name | Mojj phrase and typed entry point | Verified slice | Remaining options include |
| --- | --- | --- | --- |
| numpy.absolute, numpy.sqrt, numpy.exp, numpy.expm1, numpy.log, numpy.log1p, numpy.sin, numpy.cos, numpy.tanh | Corresponding `numpy.` phrase verbs and `jj.numpy_*` typed functions | Elementwise Float64 at every rank, including empty axes | Complex domains, dtype, masks and supplied output |
| scipy.special.erf, erfc, log_expit, ndtr | `scipy.special.ndtr y` and corresponding typed functions | Elementwise Float64, including pinned tail cutoffs | Other dtypes and supplied output. [Accuracy](../../tests/scipy/special/README.md) |
| scipy.special.expit | `scipy.special.expit y`, `jj.scipy_special_expit(y)` | Elementwise Float64 logistic sigmoid, including exceptional values | Other dtypes and supplied output |
| scipy.special.exprel | `scipy.special.exprel y`, `jj.scipy_special_exprel(y)`, `jj.Exprel.apply(x)` | Shape-preserving Float64 relative exponential with SciPy's tiny-unity and overflow conventions | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/exprel/README.md) |
| scipy.special.softplus | `scipy.special.softplus y`, `jj.scipy_special_softplus(y)`, `jj.Softplus.apply(x)` | Shape-preserving Float64 log(1 + exp(x)), including subnormal negative tails | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/softplus/README.md) |
| scipy.special.logit | `scipy.special.logit y`, `jj.scipy_special_logit(y)`, `jj.Logit.apply(x)` | Shape-preserving Float64 log odds with exact endpoint/domain checks and a stable central formula | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/logit/README.md) |
| scipy.special.i0e | `scipy.special.i0e y`, `jj.scipy_special_i0e(y)`, `jj.I0e.apply(x)` | Shape-preserving Float64 scaled Bessel I0 via the direct Cephes expansion, including extreme finite inputs | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/i0e/README.md) |
| numpy.i0 | `numpy.i0 y`, `jj.numpy_i0(y)`, `jj.I0.apply(x)` | Shape-preserving Float64 modified Bessel I0 via `exp(abs(x))*I0e(x)`, including NumPy overflow at 710 and NaN at infinities | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/i0/README.md) |
| scipy.special.i0 | `scipy.special.i0 y`, `jj.scipy_special_i0(y)`, `jj.I0.apply(x)` | Same direct unscaled kernel and upstream overflow classification as `numpy.i0` | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/i0/README.md) |
| scipy.special.i1 | `scipy.special.i1 y`, `jj.scipy_special_i1(y)`, `jj.I1.apply(x)` | Shape-preserving Float64 modified Bessel I1 via `exp(abs(x))*I1e(x)`, including SciPy overflow and NaN at infinities | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/i1/README.md) |
| scipy.special.i1e | `scipy.special.i1e y`, `jj.scipy_special_i1e(y)`, `jj.I1e.apply(x)` | Shape-preserving Float64 scaled Bessel I1 via the direct Cephes expansion, including extreme finite inputs | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/i1e/README.md) |
| scipy.special.cbrt | `scipy.special.cbrt y`, `jj.scipy_special_cbrt(y)` | Shape-preserving Float64 cube root via the same `_Libm["cbrt"]` kernel as `jj.numpy_cbrt`, within four ULP of the mathematical, NumPy 2.5.5 and SciPy 1.18.0 references on frozen finite nonzero inputs | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/cbrt/README.md) |
| scipy.special.log1p | `scipy.special.log1p y`, `jj.scipy_special_log1p(y)` | Shape-preserving Float64 log of one plus x via the same `Log1p` kernel as `jj.numpy_log1p`, within four ULP of the mathematical, NumPy 2.5.5 and SciPy 1.18.0 references on frozen inputs | Other dtypes and supplied output. [Contract and replay](../../tests/scipy/log1p/README.md) |
| numpy.add | `x numpy.add y`, `jj.numpy_add(x, y)` | Like-typed Float64 or wrapping Int64, including Bool × Int64 in either order, with trailing-axis broadcasting. Two Bool inputs return Bool OR | Other mixed pairs, casting, masks and supplied output |
| numpy.subtract | `x numpy.subtract y`, `jj.numpy_subtract(x, y)` | Like-typed Float64 or wrapping Int64, including Bool × Int64 in either order, with trailing-axis broadcasting | Other mixed pairs, Bool × Bool, casting, masks and supplied output |
| numpy.multiply | `x numpy.multiply y`, `jj.numpy_multiply(x, y)` | Like-typed Float64 or wrapping Int64; Bool × Int64 in either order returns Int64; trailing-axis broadcasting, scalar and empty arrays. Two Bool inputs return Bool AND | Other mixed pairs, explicit casting, `where` masks and supplied output |
| numpy.divide | `x numpy.divide y`, `jj.numpy_divide(x, y)` | Trailing-axis broadcasting, scalar and empty arrays | Promotion, casting, masks and supplied output |
| numpy.diff | `numpy.diff y`, `jj.numpy_diff(y, axis=k)` | Adjacent changes on Bool, first differences on Float64 and wrapping Int64, default last axis or one signed axis | Higher orders, prepend/append, unsigned inputs |
| numpy.min, numpy.max | `numpy.max axis 1 y` and corresponding typed functions | Float64, global or signed axis, typed `keepdims`, deterministic IEEE zero ties and NaN selection | Masks, supplied output, `initial` |
| numpy.var, numpy.std | `numpy.std axis 1 y` and corresponding typed functions | Two-pass Float64 reductions, signed axis, typed integer `ddof` and `keepdims` | Axis tuples, masks and supplied output |
| numpy.sum, numpy.mean, numpy.prod | `numpy.mean axis 1 y`, corresponding typed functions | Float64 whole-array and signed-axis reductions, empty lanes, typed `keepdims`. Sum and product also accept Bool and Int64 with Int64 output | Axis tuples, explicit dtype, masks and supplied output |
| numpy.cumsum, numpy.cumprod | `numpy.cumsum y`, `numpy.cumprod axis k y`, corresponding typed functions | Float64, wrapping Int64 or Bool promoted to Int64, flattened or signed-axis inclusive scans, scalar promotion | Dtype selection, supplied output |

The [worked phrase](../SYNTAX.md#numpy-array-words) composes add, diff, and sum.
The [offline replay](../../tests/numpy/replay.mojo) checks results against
fixtures from NumPy 2.5.5. Compatibility here covers value, dtype, shape and
the listed failure cases for owned Float64 nouns.

## Index reductions

`jj.numpy_argmin(y)` and `jj.numpy_argmax(y)` return the first matching index
in row-major order. A signed `axis` gives indices within that axis and
`keepdims=True` retains reduced dimensions at length one. Bool, Int64 and
Float64 inputs return Int64 indices. False precedes true, so the maximum
index of an all-false mask is zero. A NaN wins over every numeric value.
Signed zeros tie. An empty reduction axis raises.

Ordinary Mojj sentences accept `numpy.argmin`, `numpy.argmax`, `numpy.any`,
`numpy.all` and `numpy.count_nonzero`. Each reduces the whole noun by default.
For one axis, write e.g. `numpy.argmax axis _1 A`. Python’s named-array
preparation accepts these reductions with the same qualified phrase names.

## Axis permutations

`jj.numpy_transpose(a)` reverses the axes. Pass a complete axis list to choose
their order. `jj.numpy_swapaxes(a, i, j)` exchanges two axes, and
`jj.numpy_moveaxis(a, source, destination)` moves one axis or parallel lists
of axes, preserving the order of the remaining axes. All accept negative
axis indices. Each returns an independent, row-major Bool, Int64 or Float64
noun, including for an identity permutation.

## Axis reversal

`jj.numpy_flip(a)` reverses every axis. Pass one signed axis, a list, or a
tuple to reverse those axes. The phrase `numpy.flip` reverses every axis, and
`numpy.flip axis k` reverses one signed axis. `jj.numpy_flipud(a)` reverses axis 0, and
`jj.numpy_fliplr(a)` reverses axis 1. The result is an owned Bool, Int64, or
Float64 noun. The input storage is left unchanged. Duplicate axes raise.
[NumPy comparisons](../../tests/numpy/flip/holdout.py)

## Boolean predicates and selection

The typed Mojo functions `numpy_isfinite`, `numpy_isinf`, `numpy_isnan`,
`numpy_signbit`, `numpy_isposinf`, `numpy_isneginf` and `numpy_logical_not`
produce a Bool noun with the input shape. They accept Bool, Int64 and Float64. `numpy_signbit` distinguishes the two zeros and reads the
sign of a NaN. The signed infinity predicates match only their exact infinity,
returning false for either sign or payload of NaN, all finite values and zeros.
Both return false for every Bool or Int64 value.
`numpy_logical_not` is true only for either floating zero, integer zero or false
Bool; all NaNs (including signaling NaNs) and infinities map to false.
The seven names also work in ordinary Mojj. A whole-noun
`numpy.any`, `numpy.all` or `numpy.count_nonzero` composed directly
with one predicate can consume its Boolean results without allocating a mask.
For example, `numpy.any of numpy.isnan` stops at the first NaN.
[Public expression comparisons and allocation measurements](../../tests/perf/fusion-research/predicate-reduce/README.md)

`jj.numpy_where(condition, x, y)` broadcasts all three arguments on trailing
axes. The condition is Bool. The choices must share a dtype, and the result
preserves the selected bits, including NaN payloads and large integers.

`jj.numpy_any`, `jj.numpy_all` and `jj.numpy_count_nonzero` reduce the whole
noun or one signed axis, with optional `keepdims=True`. Both signs of zero are
false and all NaNs are true. On an empty lane they return false, true and
Int64 zero respectively.

## Indexed selection

`jj.numpy_take(a, indices)` gathers Bool, Int64, or Float64 values in flattened order using
Int64 indices. With a signed axis, the index shape replaces that axis.
Choose `NumpyTakeMode.RAISE` (the default), `WRAP`, or `CLIP` to handle
out-of-range indices. Clip maps negative indices to zero. Arrays support up to
64 dimensions. The rank-two transpose index map applied with `numpy.take`
versus `gather ravel` is the same atom move with different structural reads:
[take-vs-gather.mojj](../../tests/trials/primitive-basis/take-vs-gather.mojj).

`jj.numpy_take_along_axis(a, indices, axis=-1)` gathers with a separate Int64
index vector for each lane. Other axes may broadcast. For example, passing
`jj.numpy_argsort(a)` as the indices returns each row in stable sorted order.
The phrase `data numpy.take_along_axis indices` uses the last axis, and
`data numpy.take_along_axis axis k indices` selects axis `k`. The typed
`axis=None` call flattens the data and requires a vector of indices. See the
[phrase replay](../../tests/numpy/take/replay.mojo) and
[pinned NumPy comparison](../../tests/numpy/take/along.py). Signed axes work
through rank 64, including the case where NumPy 2.5.5 reaches its 63-index-array
limit.

`jj.numpy_searchsorted(sorted, keys)` returns Int64 insertion indices with
the shape of `keys`. Supply a sorted vector and keys of the same type
(Float64 or Int64). NaNs sort last. Use `NumpySearchSide.RIGHT` as the third
argument to insert after equal values. The binary search assumes sorted input
and takes logarithmic time per key.

## One-dimensional interpolation

`jj.numpy_interp(x, xp, fp)` preserves the shape of Float64 queries. The knot
vectors must be nonempty and equal in length. Coordinates may repeat and must
be nondecreasing and free of NaNs. An exact duplicate returns its last sample.
Optional `left` and `right` values fill queries outside the knot range.
Interior samples use a fused multiply-add. NumPy builds that round the
multiply and add separately can differ in the last bit.

## Sampled derivatives

`jj.numpy_gradient(y)` returns the first derivative at each point of a
one-dimensional Float64 vector. Pass uniform Float64 spacing or one coordinate
per sample as the second argument. Use `edge_order=1` (default) or `2` to
choose the endpoint formula. Zero spacing and repeated coordinates follow
NumPy’s Float64 IEEE arithmetic.

## One-dimensional signals

`jj.numpy_convolve(a, v)` returns the full convolution of two nonempty
Float64 vectors. `jj.numpy_correlate(a, v)` defaults to valid overlap.
Both accept `jj.NumpySignalMode.FULL`, `.SAME`, or `.VALID`. Wide dot
products can round differently with Accelerate and with the portable kernel,
including at the boundary of overflow. [Examples and numerical contract](../../tests/numpy/signal/README.md)

## Spatial distances

The typed Mojo functions `scipy_spatial_distance_cityblock`,
`scipy_spatial_distance_euclidean`, `scipy_spatial_distance_chebyshev`,
`scipy_spatial_distance_canberra`, and `scipy_spatial_distance_braycurtis`
take two equal-length `List[Float64]` vectors and return a scalar.
`scipy_spatial_distance_sqeuclidean` computes the dot product of the coordinate
differences with themselves. The optional Accelerate backend and the portable
fused sum can yield different overflow classifications. See the
[distance contracts and pinned edge cases](../../tests/spatial/README.md).

## Inventory

The [searchable CSV](scientific.csv) records one qualified name, its discovery kind, its fit, and the reason for the rating. These are rule-based estimates for porting the core operation. The middle category includes unreviewed entries that have no more specific rule. Assignment to a category does not establish upstream compatibility.

| Release | Great | Middle | Terrible | Total |
| --- | ---: | ---: | ---: | ---: |
| NumPy 2.5.5 | 120 | 1,291 | 1,076 | 2,487 |
| SciPy 1.18.0 | 68 | 2,190 | 2,232 | 4,490 |

Coverage combines public Python function and method entries from each project's Sphinx inventory with non-class callable exports of the documented public modules. The generator also follows canonical submodules in explicit export lists. Runtime discovery captures ufuncs, distribution objects, aliases, and public Fortran wrappers, including BLAS and LAPACK symbols that a module's `__all__` omits. Qualified aliases have separate rows. Classes, undocumented instance methods, private names, C/Cython-only APIs and the optional NumPy mypy plugin are outside this census. See the [NumPy reference](https://numpy.org/doc/2.5/reference/) and [SciPy reference](https://docs.scipy.org/doc/scipy-1.18.0/reference/).

To reproduce from the repository root with a temporary Python environment, run the commands below. The Python packages are inventory tools only. Mojj builds and runs with its existing Mojo dependencies.

```sh
api_dir=$(mktemp -d)
curl -fsSL https://numpy.org/doc/2.5/objects.inv -o "$api_dir/numpy.inv"
curl -fsSL https://docs.scipy.org/doc/scipy-1.18.0/objects.inv -o "$api_dir/scipy.inv"
uv run --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 \
  python tools/inventory_scientific.py "$api_dir" "$api_dir/scientific.csv"
cmp docs/inventory/scientific.csv "$api_dir/scientific.csv"
```

### Which names can I use?

With the same `api_dir` and wheels, generate a separate spelling report.

```sh
uv run --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 \
  python tools/scientific_reach.py "$api_dir" "$api_dir/report"
cmp docs/inventory/reach-dec23/phrase-aliases.csv "$api_dir/report/phrase-aliases.csv"
uv run --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 \
  python tests/test_scientific_reach.py
```

`reach.csv` keeps the fit rating when one exists and adds other public
Python objects in the two Sphinx inventories, excluding modules, plus
classes exported by the modules visited above. The report checks every
old name and ten sentinels including `numpy.ndarray.shape`,
`numpy.ufunc.reduce`, `scipy.linalg.blas.dgemm` and `scipy.sparse.csr_matrix`.
`summary.json` records input hashes, wheel tags, versions and the report hash.

On macOS arm64 with CPython 3.13.11 the union contained 8,289 names.
The live phrase registry accounted for 121. Another 15 had a typed-only
mapping, including the three byte and text utilities. The CSR adapter
has no exact upstream name and appears separately in the summary.
These counts measure spellings. They say nothing about full option,
dtype or error compatibility, or operations expressible via J phrases.

Among the 8,153 unmapped names, 124 shared an exported Python object
with a registered word. For example, use `numpy.absolute` in a phrase
even though NumPy exposes the same object as `numpy.abs`. The
`same_object` column records identity within one Python process. It
cannot establish equivalence between distinct implementations. Unlisted
instance members remain outside this report.

### Which aliases have a numeric route?

The [124 alias pairs](reach-dec23/phrase-aliases.csv) were identical across
the two reports on each platform. All 124 alternate spellings are rejected
by `mojj.prepare`. Use the exact name in the second column only when its
input and result contract fits.

| Alternate spelling | What the installed Python test checks |
| --- | --- |
| 109 re-exports under `numpy.matlib` | Unknown qualified word. Matrix subclass behavior is outside this check. |
| `numpy.char.add` and `numpy.strings.add` | Both share the `numpy.add` object. NumPy concatenates string arrays, which Mojj rejects. |
| 12 top-level NumPy aliases and `scipy.special.sinc` | Each registered phrase matches a 2×3 Float64 example and the boundary samples below. Results own their storage. |

Run `pixi run test-python-reference` for these checks. The boundary vector
has 38 entries, including signed zeros, subnormals, the neighbors of ±1,
infinities and NaNs. Ten unary calls read it in reverse stride order.
Three binary calls broadcast a row against a column to check every ordered
pair. The 4,712 results must match shape, dtype, non-NaN signs and values
within relative tolerance 2e-15 with no absolute slack. The test also
checks that the named bindings reject a `where` option for ufuncs and
an `axes` option for `numpy.transpose`. Warnings, NaN signs, subclass
dispatch and the full option set are outside this check.

All ten census sentinels were unmapped on both targets. They include
`numpy.ndarray`, its `shape`, `dtype` and `sum` members, `numpy.ufunc.reduce`,
`numpy.random.Generator.uniform`, `scipy.sparse.csr_matrix`,
`scipy.linalg.blas.dgemm`, `scipy.linalg.lapack.dgesv` and `scipy.stats.norm`.
The phrase `numpy.sum` does not register the array method. Similarly, the
CSR product below does not expose a sparse matrix constructor.

### Where do the targets differ?

On December 23 the same commands reproduced all 6,977 fit rows byte for
byte on both targets. The expanded report reproduced twice on each
target, using the same two Sphinx inventories.

| Target and Python | Spellings | Phrase | Typed only | Unmapped | Unmapped with a phrase alias |
| --- | ---: | ---: | ---: | ---: | ---: |
| [macOS arm64, 3.13.11](reach-dec23/macos-arm64.json) | 8,289 | 121 | 15 | 8,153 | 124 |
| [Linux x86-64, 3.13.18](reach-dec23/linux-x86_64.json) | 8,291 | 121 | 15 | 8,155 | 124 |

The [eight differing names](reach-dec23/differences.csv) are all unmapped.
The NumPy documentation lists the same extended-precision attributes on
both targets. The Linux wheel also exports
`numpy.float128` and `numpy.complex256` as classes. They share identity
with `numpy.longdouble` and `numpy.clongdouble`, respectively. The
`numpy.matlib` re-exports add two names to the Linux union and change
the alias lists. There were no SciPy differences.

Linux ran under x86-64 emulation on the same Mac with the official
`python:3.13-slim` image and binary wheels. The reports record wheel
tags, versions and hashes. This comparison does not isolate CPU effects
from the OS, wheel or Python patch release. It does not test the actual
precision of any dtype. To compare fresh reports, run `diff -U0` on the
two sorted `reach.csv` files and inspect the `api` column of changed rows.

## Sparse matrix–vector products

`jj.scipy_sparse_csr_matvec(data, indices, indptr, x, rows=m, cols=n)`
multiplies a Float64 CSR matrix by a dense Float64 vector. Each stored entry,
including duplicates and explicit zeros, contributes one fused multiply-add
in row storage order. SciPy wheels using separate multiplication and addition
can differ on rounding-sensitive rows. The final row offset determines the used capacity.
The result contains one value per row, including zero for an empty row.

## Log-sum-exp

`jj.scipy_special_logsumexp(y, axis=None)` reduces an unweighted Float64
array over all atoms or one signed axis. Each empty lane returns negative
infinity, including a whole multidimensional empty array. SciPy 1.18.0 raises
on the latter input. The calculation scales very small terms before summing
them, which can recover a representable result when individual exponentials
underflow. Near cancellation, the observed absolute error can be small while
the result differs by many ULPs. A 16-term M4 case near 0.03279 differed by
32 result ULPs (2.22 × 10⁻¹⁶ absolute). Near zero, even the sign of the
mathematical result can be lost to rounding. [Accuracy checks](../../tests/scipy/logsumexp/holdout.py)

## Softmax and log-softmax

`jj.scipy_special_softmax(y, axis=None)` returns Float64 probabilities with
the shape of `y`. Its logarithmic counterpart, `jj.scipy_special_log_softmax`,
computes log-probabilities directly and can retain tiny negative values at the
peak even when its probability rounds to one. Both normalize over all elements
or one signed axis. A zero-length reduction axis raises.

A NaN anywhere in a lane, or a lane containing only negative infinities, gives
NaNs throughout. For a lane containing positive infinity and no NaNs, softmax
gives all NaNs. Log-softmax gives NaN at each positive infinity and negative
infinity elsewhere. [Numerical checks](../../tests/scipy/softmax/holdout.py)

## Stable sorting

`jj.numpy_sort(a)` sorts the last axis in ascending order. `jj.numpy_argsort(a)`
returns the Int64 indices that put each lane in that order. Both accept a signed
axis, or `None` for a flattened result, on owned Bool, Int64 and Float64 data.
Equal values retain their original order. This applies to signed zeros and to
NaNs, which sort after all numeric values with their original bits intact.

Flattening a scalar produces a one-element vector. With an explicit axis, a
scalar value sort raises and a scalar index sort accepts 0 and −1 and returns
`[0]`. [Sorting checks](../../tests/numpy/sort/replay.mojo) · [M4 measurements](../../tests/perf/sort/README.md)

## Simpson integration on a uniform grid

`jj.scipy_integrate_simpson(y, dx=1.0, axis=-1)` integrates owned Float64
samples with spacing `dx` along one signed axis. The result drops that axis.
One finite sample gives zero for finite spacing. Two samples use the trapezoid
rule, and an even number of four or more samples uses the uniform-grid
Cartwright correction on the final interval. A zero-length sample axis raises.

The implementation forms each three-sample panel as it sums it. With finite
samples it can recover from an overflowing intermediate panel, including some
cases where the final integral is small. Ordinary finite sums can still lose
a small term to cancellation. With unit spacing and samples
`[DBL_MAX, 1, 0, 0, -DBL_MAX]`, the computed integral is zero and the exact
integral is 4/3. [Exact-weight and SciPy comparisons](../../tests/scipy/simpson/holdout.py)

## Joining arrays

`jj.numpy_concatenate(inputs, axis=0)` joins a nonempty `List[Noun]` along
an existing signed axis. Other dimensions must agree. With `axis=None`, it
flattens each input in row-major order and accepts scalars.
`jj.numpy_stack(inputs, axis=0)` inserts a new signed axis into equal-shaped
inputs, including scalars. Both return owned storage, promoting Bool to Int64
or Float64 as needed. Joining same-type inputs preserves every stored bit.
[Mixed-type and shape checks](../../tests/numpy/join/holdout.py)

## Entropy and logarithmic products

`jj.scipy_special_entr(x)` computes −x log(x) for positive Float64 inputs,
zero at either signed zero, and negative infinity on negative inputs.
The phrase `numpy.sum of scipy.special.entr` and the same phrase with
`numpy.mean` read mapped values into the pairwise reducer. A sum whose NaN
payloads disagree falls back to the eager map.
`jj.scipy_special_rel_entr(x, y)` computes x log(x/y) on positive inputs,
using `log1p` for close ratios. It gives zero for x = 0 and y ≥ 0,
positive infinity outside the domain, and propagates NaN.

`jj.scipy_special_xlogy(x, y)` and `jj.scipy_special_xlog1py(x, y)` compute
x log(y) and x log(1 + y). Both give positive zero when x is zero and y is
any non-NaN value. The binary operations accept owned Float64 scalars and
arrays with trailing-axis broadcasting. [High-precision checks](../../tests/scipy/entropy/holdout.py)

## Trapezoidal integration along an array axis

`jj.numpy_trapezoid(y, axis=-1, dx=1.0)` and `jj.scipy_integrate_trapezoid(y, axis=-1, dx=1.0)` integrate an owned Float64 array with scalar Float64 spacing. Alternatively, pass keyword-only `x: Noun`: one owned Float64 coordinate vector shared by all lanes, with length exactly equal to the selected axis extent. Coordinates are used in supplied order without sorting. The signed `axis` may be positional; `x` and `dx` are exclusive keyword-only overloads. Both typed calls remove the chosen axis, which defaults to the last axis. Lanes with zero or one sample integrate to positive zero, including nonfinite spacing or coordinates. Each panel evaluates `spacing * (right + left) / 2` before summation, where spacing is `dx` or `x[i+1] - x[i]`. In a Mojj phrase or Python `prepare`, use `numpy.trapezoid A` or `scipy.integrate.trapezoid axis k A`, replacing `k` with a signed integer; these forms retain unit spacing. Prepared inputs are Float64 vectors and matrices. The list overloads of `jj.trapezoid` also accept a scalar spacing or explicit sample coordinates. [Axis examples and numerical checks](../../tests/numpy/trapezoid/README.md)

## Cumulative trapezoidal integration

`jj.scipy_integrate_cumulative_trapezoid(y, dx=1.0, axis=-1)` returns
successive trapezoidal integrals along one signed axis of an owned Float64
array. Pass a Float64 coordinate vector as the second argument to integrate
with repeated, increasing, or decreasing coordinates. With one sample,
zero or one coordinate is valid. A zero-length integration axis raises.
Omitting `initial` shortens the axis by one. Passing `initial=0.0` or
`initial=-0.0` prepends that signed zero and retains the original shape.

Each interval rounds its panel before the ordered prefix sum. Forming the
sum of two large samples can overflow even when the exact panel is finite.
When there are zero lanes, Mojj returns an empty result without evaluating
coordinate differences. NumPy's warning controls have no counterpart here.
[Ordered-scan checks](../../tests/scipy/cumulative_trapezoid/holdout.py)

## Weighted average

`jj.numpy_average(y, axis=None, weights=w, keepdims=False)` averages owned
Float64 samples over the whole array or a signed axis. Weights can have the
same shape as the samples, or be a vector matching the selected axis. The
weighted reduction rounds each product and follows the same summation order
as multiplying first, without storing the product array. Negative weights are
valid. Any computed zero weight sum raises before the products are evaluated.

Without weights, this follows NumPy average's empty-output behavior. For shape
`(0, 3)` reduced along axis 1, an unweighted call raises; matching empty
weights return an empty result. Axis-vector weights with a zero sum raise
even when the output is empty. [Pinned comparisons](../../tests/numpy/average/holdout.py)
