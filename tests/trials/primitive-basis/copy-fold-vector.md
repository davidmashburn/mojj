# Arbitrary vector counts by a right fold

[The staged phrase](copy-fold-vector.mojj) copies from a scalar or vector
source using a vector of arbitrary nonnegative counts. The controls may
be Bool, Int64, or Float64 accepted by native COPY's integer conversion.
With a vector source the count and item lengths must agree. With a scalar
source every count refers to that scalar. The stages preserve the source
dtype, including empty results, and impose no uniformity condition on
the counts. The claim assumes that the input records and their
intermediates fit.

## Carrying count and source through insert

The first stage normalizes the controls to Int64 by reshaping zero-volume
data and reading the resulting extents. For each bit position `j` below
62, it tests whether the count modulo `2^(j+1)` is at least `2^j`. For
bit 62 it uses Mojj's zero divisor convention, which returns the whole
count. These operations are exact on the accepted Int64 count range. A
63-element Int64 cumulative product of `1 2 2 … 2` supplies the weights
through `2^62` without overflow.

Dyadic `stitch` combines each 63-atom Bool header and one source atom
into a row. Bool headers are exactly representable in each source dtype.
The packed row retains that dtype, and no arithmetic reads its source
atom. The padding stage appends one zero-filled terminal row. Monadic `insert`
passes each preceding record as the left argument of the step, with the
result for the suffix on its right. The terminal row itself is insert's
seed and has rank one. A real suffix has shape `[1, length]`. The step
reads the second dimension, defaulting to zero for the terminal row, and
takes that many atoms from the raveled state. It reconstitutes the left
count by testing the header atoms for inequality with zero, weighting the
Bool result in Int64, and summing. It then reshapes the raw source atom
to that length, prepends the run to the suffix, and adds the single
leading dimension that tags the new suffix. The final extraction handles
the seed-only empty source case as well as real suffixes.

For source `0 1 0`, counts `1 2 0` and `0 2 1` survive packing as
different records. The fold returns `0 1 1` and `1 1 0`, respectively.
The count header carries the information that [rank assembly](copy-assembly-rank.md)
loses if it materializes run blocks and keeps only their zero padding.
A count of zero creates a zero-length run. No sentinel value is reserved
in the source's atom space. Sign bits, signed zeros, signaling NaNs and
their payloads pass through the structural operations.

## Space and the one-slot collision

For `n` count cells and output length `m`, the staged fold uses a
`[63,n]` Int64 residue table and a `[n+1,64]` padded record noun of the
source dtype. The fold's materialized runs and suffix states have at most
`m` source atoms each. It needs neither a dense Int64 position per output
atom nor a padded `[n,max(counts)]` run matrix. Its input-sized temporary
cost is substantial. For example, at `n = Int.MAX // 63 + 1` the
residue extent product alone overflows Int64, while native COPY with two
Bool vectors of length `n` and all zero controls has representable
input and output extents. This is a checked-size argument and involves
no allocation of those inputs. The fold also recopies suffixes. For
all-one controls with length `n`, the sum of copied suffix lengths
is quadratic in `n`. No runtime or peak-memory benchmark was run.

Packing a raw count in one numeric slot with the source atom gives two
different failures. Stitch promotes distinct Int64 counts `2^53` and
`2^53+1` to the same Float64 value when the payload is Float64. The two
logical native output lengths differ and both pass the Float64 byte
bound. With the same Int64 control `2`, raw stitch also maps a Bool
source `[true]` and an Int64 source `[1]` to identical Int64 records.
Native COPY returns different dtypes for these small fixtures. Any
fold receiving only those merged records inherits the collisions.
The Boolean header escapes that restriction. These controls do not
restrict encodings that retain additional information.

In the more specific case of a fixed-width Bool record that alone must
encode a source atom and its run length, a 63-slot row is too small.
Counts from 1 through `Int.MAX` distinguish two source atoms at each
count, and zero contributes one additional run. Those `2^64-1`
distinct logical runs require at least 64 Bool slots. This bound applies
to the record format alone, allowing all native-representable lengths
and keeping the count or item nowhere else. The 63-bit header plus one
Bool payload attains that width.

## Leaf bill

The actual parser accepts the three stages at 56, 58 and 10 AST nodes.
Standalone leaf counts are 17 for encoding, 19 for folding, and 6 for
extraction, for a union of 26.

| Class | Billed leaves |
| --- | --- |
| Verb M | `CURTAIL`, `GREATER_EQUAL`, `HEAD`, `LAMINATE`, `NUMPY_CUMPROD`, `NUMPY_TRANSPOSE`, `RAVEL_APPEND`, `SHAPE_RESHAPE` |
| Verb D | `DROP`, `HEAD`, `LESS_EQUAL`, `MAGNITUDE_RESIDUE`, `PLUS`, `RAVEL_APPEND`, `SHAPE_RESHAPE`, `STITCH`, `TIMES`, `UNEQUAL` |
| Modifiers | `INSERT/M` and `INSERT/D` |
| Literal Bool | Scalars `0` and `1`, vector `0 0` |
| Literal Int64 | Scalars `2`, `62`, `63` |

The expanded spelling of the combined dyad exceeds the parser's
512-byte cap. The evidence is for the stages in the trial.

## Equivalence boundary

This is a staged phrase. The exact typed replay is set up to invoke its
three parsed stages directly. `records` invokes stitch,
`residue insert` is a dyadic table, and `step insert` is a monadic
reduction whose reshape and append do the copying. None invokes `copy`,
`filter` or dyadic `#`. The two dotted NumPy operations supply
integer prefix products and move the Bool count headers.

Direct vector count cells and scalar or vector sources are the scope.
A scalar control with a vector source, multidimensional source items,
higher-rank count frames, malformed typed storage, storage exhaustion
and substitutability under modifiers are outside it. Errors can arise
at different stages, including mismatch and noninteger controls with a
different diagnostic. Overflow of a suffix length comes from checked
append, and a large run can fail allocation before the fold checks the
final length. The evidence is a new bounded construction for COPY D,
with no general inexpressibility claim.

## Verification

On the pinned macOS arm64 toolchain, the parser and billing audit passed.
The exact CLI displayed the same result for the staged phrase and
native COPY on the first Bool fixture. The full seven-block CLI check
and the exact typed replay were interrupted to relieve host memory
pressure. The non-optimized `--host-witness` run passed 1,703 exact
COPY comparisons, 393 count-header and payload probes, seven paired
rejections and two raw-stitch collisions. It uses Mojo integer
operations for extracting and decoding count bits and Mojo conditionals
for detecting the seed. It uses production reshape for count validation
and run construction, stitch for packing, take for padding and
extraction, and drop, append, laminate and `Insert` for folding. These
checks cover the construction and its bit-preserving paths
independently of executing the complete parsed phrase.

## Reproduce from the repository root

```sh
pixi run python3 -B tests/trials/primitive-basis/copy-fold-vector.py --audit
pixi run python3 -B tests/trials/primitive-basis/copy-fold-vector.py --host-witness
pixi run python3 -B tests/trials/primitive-basis/copy-fold-vector.py
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/copy-fold-vector.mojj
```
