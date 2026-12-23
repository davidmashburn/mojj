# NumPy pilot contracts

The three words compose on Float64 and Int64. For the matrix and offset in the
[oracle replay](README.md#coverage-and-numerical-policy), addition yields
`[[11, 22, 34], [13, 25, 38]]`, first differences along columns yield
`[[11, 12], [12, 13]]`, and row sums yield `[23, 25]`. Each result remains
Float64. With Int64 inputs the same pipeline gives the same values as Int64.

| Word | Typed Mojo and compiled phrases | Outside the supported contract |
| --- | --- | --- |
| [numpy.add](../../src/mojj/numpy_arrays.mojo) | Two Float64 nouns, two Int64 nouns, two Bool masks (logical OR) or one Bool and one Int64 noun. Align trailing dimensions. Missing and singleton dimensions broadcast. Scalars and zero extents participate. | Mixed Float64 inputs, other promotion, casting options, supplied outputs and masked writes. |
| [numpy.diff](../../src/mojj/numpy_arrays.mojo) | First forward differences on Float64 or Int64 and adjacent changes on Bool. The last axis is the default. One signed axis of length k becomes length max(k − 1, 0). Scalars raise an error. | Unsigned differences, arbitrary order, prepend and append. |
| [numpy.sum](../../src/mojj/numpy_reductions.mojo) | Float64 stays Float64. Bool counts and wrapping Int64 totals return Int64. All atoms by default. One signed axis removes that dimension. Scalars accept axes 0 and −1. Empty lanes sum to zero (positive for Float64). Typed Mojo alone offers `keepdims`. | Requested accumulator dtype, axis tuples, initial value, masks and supplied outputs. |

Int64 addition, subtraction and summation wrap modulo 2⁶⁴. The literals `0` and `1`
are Bool in phrases. Use `1.0` for a floating offset. An explicit phrase
axis is a literal, as in `numpy.diff axis _1`. Native callers can pass
an integer at runtime. These kernels check noun storage and output sizes.
Their rank and empty-shape limits differ from NumPy's. For example, the
[native tests](../test_numpy_kernels.mojo) include an empty shape with
two extents of `Int.MAX`.

## Prepared Python calls

`jj.prepare("numpy.sum axis 1 numpy.diff axis 1 A numpy.add offset")`
takes exactly the two named bindings `A` and `offset`. Supply native-endian
Float64 ndarrays of rank zero through two, subject to the phrase's shape
constraints. Pass axes in the sentence. Extra call keywords raise
`TypeError`, including `out` even when it aliases an input. The binding
reads array storage without NumPy's ufunc or array-function dispatch.
Masked arrays are rejected. Other ndarray subclasses can lose their
metadata during normalization. Use plain arrays for this contract.

Read-only, transposed, reversed and unaligned inputs are accepted. The
[binding](../../python/src/mojj/_arrays.py) converts layout when needed.
A complete eligible Float64 axis pipeline can borrow the normalized inputs.
When a computed operand is integral, the [axis optimization](../../python/array_runtime.mojo)
falls back to the original instructions. For instance,
`numpy.sum axis 1 numpy.diff axis 1 numpy.argsort A` operates on Int64
indices and returns an Int64 array. In `numpy.sum axis 1 numpy.diff numpy.signbit A`,
the difference produces a mask and the sum counts sign changes by row.
The returned ndarray owns its storage, including for scalar results.
The [allocation trial](../perf/fusion-research/prepared-borrow/README.md)
recorded six native allocations and 192 requested bytes for a borrowed
2 × 3 row reduction versus eleven and 688 bytes with owned inputs.
The two contiguous Float64 inputs contain 72 bytes in total. The final
two-element copy into NumPy transfers 16 bytes. Native allocation counts
exclude NumPy layout conversion and output allocation.

## Evidence and limits

| Word | Float64 value cases in [fixtures.json](fixtures.json) | Also replayed in Python | Rejection cases in both | Additional evidence |
| --- | ---: | ---: | ---: | --- |
| numpy.add | 10 | 8 | 2 | [Int64 wrapping and type checks](int_add/checks.mojo) |
| numpy.diff | 12 | 10 | 3 | [Int64 differences](int_accumulation/replay.mojo) |
| numpy.sum | 16 | 13 | 3 | [Reduction cases](reductions/replay.mojo) and [integral sums](README.md#integral-sums) |

Counts exclude the composed example. The Python replay skips rank-three
inputs. The [installed tests](../../python/tests/test_api.py) also check
input and output ownership, invalid options, strided layouts and changing
broadcast shapes on one callable. Run `pixi run test-python-reference` for
that boundary and the [offline replay](README.md#replay-offline) for Mojo.

Check dtype and shape before values. Addition and differences use exact
finite bits. Contiguous sums use pairwise grouping and strided lanes
accumulate in index order. The [sum tolerance](README.md#coverage-and-numerical-policy)
accounts for ordering differences. The oracle checks NaN classification.
Matching payloads, Python warning behavior and exact upstream exception
text are outside these checks.
