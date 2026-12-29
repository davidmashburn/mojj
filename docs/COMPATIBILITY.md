# J compatibility ledger

Mojj implements a compiled, numerical subset of J. This ledger separates supported behavior, intentional differences from J, and the limits of the recorded checks. For phrase syntax, see the [syntax guide](SYNTAX.md).

## Contract

| Surface | Supported contract | Explicit boundary |
| --- | --- | --- |
| Nouns | Value-owned homogeneous arrays; Boolean, Int64, Float64 | No complex, extended integers, or boxed nouns |
| Arithmetic | <code data-mojj><strong>+</strong> <strong>-</strong> <strong>&#42;</strong> <strong>%</strong></code>, real powers/logs/roots, residue, min/max, comparisons, circle and Boolean verbs | Unsupported valences raise; negative square root raises |
| Trains | Hooks, forks, cap, longer verb trains, constant noun branches | Verb trains only; no arbitrary adverb/conjunction trains |
| Modifiers | <code data-mojj><ins>@:</ins></code>, rank-sensitive <code data-mojj><ins>@</ins></code>, noun and verb bond, reflex, rank, insertion/table, prefix/suffix, dot and fixed verb repetition (<code data-mojj><ins>^:</ins></code>) | Repetition takes one integer literal from 0 through 1024. Inverse, convergence and array-of-count forms are unsupported. A noun-bound verb supports monadic use only |
| Grammar | Relevant J parse-table rows, numeric nouns and sentences, groups | No assignment or names within standalone literals; no foreigns, control flow, or dynamic evaluation |
| Aliases | Words and symbols normalize before parsing | No whitespace pipeline mode |
| Execution | Literal-specialized typed verbs; fresh result storage | No promised fusion, allocation optimization, or performance parity |

`Noun.rank` distinguishes an atom from a singleton vector. Atomic arithmetic
uses J prefix agreement. For example, a length-two vector extends along the rows of a two-by-three matrix.
Tally returns an exact integer count. Integer arithmetic checks overflow and
raises; it does not wrap or silently approximate. This intentionally differs
from J's overflow promotion. Arithmetic on Boolean nouns promotes to integer
storage where required; mixing integers with Float64 uses Float64. Division and
square root use Float64. This is a documented storage policy, not a claim of
matching every J result type.

Hooks, forks, whole-result composition, and noun binding have infinite monadic
rank. `@` inherits the inner verb's ranks. Explicit rank selects trailing cells and agrees the leading frames. A negative rank is relative to the argument when the verb runs. Enclosing modifiers see that rank as infinite. Noun binding's
dyadic repeated-application meaning remains outside the supported vocabulary.

Insertion is grouped from the right, including for non-associative operations.
The empty identities for retained arithmetic are zero for addition/subtraction
and one for multiplication/division. Unsupported identity inference raises.
Mojj uses IEEE Float64 division. Zero divided by either sign of zero yields
NaN. A finite nonzero dividend divided by zero yields signed infinity.
Consequently, `sum divide tally` on an empty vector and `1 log 1` both yield
NaN. J returns zero for zero over zero.

Typed Float64 `Sum` and `Mean` use the same right grouping as the phrases.
On an empty vector, the sum is zero and the mean is NaN.

## Compiled phrase optimization

To check an implementation against the written definition, evaluate both
`jj.Expr["sum of (times reflex)"]` and
`jj.Expr["sum of (times reflex)", optimize=False]` on the same input.
The second form skips phrase rewriting and specialized dispatch throughout
the expression, including nested verbs and bound nouns. For
`numpy.isfinite`, `numpy.isneginf` and `numpy.isposinf`, it executes the
[defining phrases](PRIMITIVE-BASIS.md#checked-implementations-of-point-free-phrases)
behind the named words. Both modes share the parser and the remaining
primitive implementations. An error in a shared primitive still needs
an independent test.

On Float64 vectors, `sum suffix` computes all suffix sums in one backward pass.
Each element uses the right-fold result for the suffix that follows it. If the
first suffix sums to NaN, the evaluator uses the generic folds to preserve
their NaN payload selection.
The first differences phrase `(behead x) - curtail x` reads adjacent elements
directly when both slices refer to the same session name. Its verb form
`behead minus curtail` also accepts a runtime noun.

### Mapped sums and means

Mojj recognizes one or more maps followed by a sum or mean in a chain of `of`
compositions. For example, these definitions can use the same loop.

<pre data-mojj="mojj"><code><em>energy</em> <em>is</em> <strong>sum</strong> <ins>of</ins> (<strong>times</strong> <ins>reflex</ins>)
<em>meanSquare</em> <em>is</em> <strong>mean</strong> <ins>of</ins> <strong>square</strong>
<em>rootMeanSquare</em> <em>is</em> <strong>sqrt</strong> <ins>of</ins> <strong>mean</strong> <ins>of</ins> (<strong>times</strong> <ins>reflex</ins>)</code></pre>

Read the last definition from right to left. Multiply each value by itself,
average the products, then take the square root. The compiler sees that
sequence whether the parentheses group `sqrt of mean` or
`mean of (times reflex)`. It preserves the written grouping for descriptions
and derivatives. It never moves a reduction across `atop` or `rank`.

The loop accepts a Float64 vector. Each map can square, double, halve, take
the magnitude or take the reciprocal. For example, `mean of square of halve`
halves each value and rounds it before squaring. The loop needs no temporary
vector for either map. Applying the maps one at a time can select the same
loop. For a vector `x`, `sum square halve x`, `(sum of square) (halve x)`
and `sum (square of halve) x` all halve, square and sum in that order.

On a single Float64 input, `times reflex` and `plus reflex` also select the
square and double implementations outside a reduction. This works for a
scalar or an array of any rank. Two-argument calls retain their usual
behavior. Integer overflow still names the written dyad.

Two preparations can feed the map directly. In
`mean of square of (identity minus mean)`, the ordinary mean is computed
first, then subtracted from each item as the loop reads it. In a two-argument
call to `sum of square of minus`, the right input can be a Float64 scalar
or a Float64 vector of the same length. Other inputs use the written verbs.

The loop rounds each operation as it would when writing an intermediate
array. The last mapped item starts a nonempty sum. Each earlier item is
added on the left, preserving right grouping. Empty sums start at positive
zero. Only a mean divides by the length. A NaN result triggers replay
before any outer verb to preserve the original payload selection.
The [Lean proof](../tests/trials/lean-mapped-fold/README.md) establishes
the traversal equivalence for pure, total maps with identical rounded
results. Native tests check concrete arithmetic and error behavior.

The [square fold benchmark](../tests/perf/phrase-optimizer/README.md#square-fold-benchmark)
compares nested energy with explicit multiplication and reduction.
The [composition benchmark](../tests/perf/phrase-optimizer/README.md#whole-result-compositions)
measures six phrases before and after matching across parentheses.
Compilation reuses the selected code across inputs. Each call still reads
its current data.

### Squaring before a NumPy reduction

`numpy.sum of square`, `numpy.sum of (times reflex)` and
`numpy.sum of numpy.square` can feed each rounded square directly to
the NumPy-compatible pairwise sum. The same applies to `numpy.mean`.
Applying the words directly, as in `numpy.sum square x`, can use the
same loop. The last map before reduction can also be `numpy.absolute`
or `scipy.special.entr`. This restriction keeps opposite infinities from
meeting during addition.

Earlier maps can square, double, halve, take the magnitude or take the
reciprocal. Each rounds in written order. For example, `numpy.sum square
halve x` squares each rounded half. In `numpy.sum square x - y`, subtraction
still builds its own result. Outer verbs such as the square root in
`sqrt of numpy.mean of square of halve` run after the replay decision.

These whole-array reductions accept Float64 arrays of any positive rank.
They keep NumPy's grouping, which can give different low bits from Mojj's
right-grouped `sum`. Conflicting NaN signs or payloads trigger the original
evaluation, which can make those cases slower. The [pairwise proof](../tests/trials/lean-mapped-fold/README.md#why-a-pairwise-sum-sometimes-needs-replay)
shows why checking the quieted NaN bits suffices under its arithmetic assumptions.

Scalars, explicit axes and integer inputs use the written verbs. This
distinction matters for integers. Mojj checks multiplication for overflow
and `numpy.square` wraps.

### Adjacent pairs

A sum of two-sample window means, as in `sum 2 mean prefix x`, reads
each pair directly. Other shapes and dtypes use the existing verbs, as do
pair means whose sum is NaN. See the [phrase benchmark](../tests/perf/phrase-optimizer/README.md).

A sum can also consume adjacent pairs directly. In
`sum of halve of (behead plus curtail)`, each pair contributes half its sum.
In `sum of abs of (behead minus curtail)`, each pair contributes the magnitude
of its difference. The rule accepts either pairing verb with either map on
Float64 vectors of length two or greater. It preserves the right fold and
replays the original verbs when the sum is NaN. [Examples and timings](../tests/perf/phrase-extensibility/README.md)

### Pointwise operations and differences

Whole-result compositions of scalar-bound addition, subtraction, multiplication,
division and first differences can share one output loop on Float64 vectors. For example,
`numpy.diff of (2.5 bind numpy.add)` reads and offsets adjacent input
elements as it computes their difference. The compiler also recognizes the
`behead minus curtail` train and scalar literals bound on either side of
`plus`. Each fused region admits at most two differences to bound repeated
input reads. Rank, dtype and axis guards preserve ordinary evaluation for
other inputs. [Held-out composition and timings](../tests/perf/fusion-research/automatic/README.md)

Straight chains of two or more supported scientific maps and scalar-bound
arithmetic operations share an output loop on owned Float64 arrays of any
rank. The output retains its shape. For example,
`numpy.cos of (numpy.absolute of numpy.sin)` reads each input atom once.
[Public expression timings and allocation counts](../tests/perf/fusion-research/ranked-pointwise/README.md)

Composing one of the scientific unary words with `numpy.diff` can reuse its
value in adjacent outputs. For example, `numpy.diff of numpy.sin` evaluates
each required sine once. The planner uses a small rolling buffer for the
measured expensive unary producers and up to two differences. [Schedule comparisons and limits](../tests/perf/fusion-research/scientific/README.md)

The window inner product `((# @ [) ]\ ]) (+/ . *) (|. @ [)` takes a kernel
on the left and a signal on the right. For Float64 vectors and a nonempty
kernel, it can compute each output directly from the signal. Replacing
`(|. @ [)` with `[` selects correlation. Both forms round each product
and sum from the right. A kernel longer than the signal has zero placements.
Empty kernels and results containing NaNs use ordinary evaluation.
[Window semantics and M4 measurements](../tests/perf/convolution/fused/README.md)

## Numerical evidence and limitations

Discriminating fixtures cover hooks versus composition, forks, derived mean,
right-grouped subtraction, left/right binding, noun-sentence evaluation,
rank-sensitive composition, modifier binding, zero division, and unsupported
complex-producing input. Typed and string tests also cover exact integers above
2**53, overflow, empty vectors, dtype transitions, shape disagreement, and reuse.

Floating results use Float64 with contraction disabled in the provided tasks.
Checks use exact equality for exact small results and absolute tolerance 1e-12
for the small reference fixtures. This is not a general error bound or a bitwise
portability claim. J may use different reduction kernels and accumulation orders;
right grouping alone does not promise matching floating cancellation behavior.
Real circular and hyperbolic verbs use Float64 LLVM intrinsics and platform math functions. The circular selectors for sine, cosine, and tangent reject magnitudes above 596313653.72958016, matching the pinned runtime. Exhaustive IEEE behavior across platforms remains unverified.

Rank and window operations infer empty result shapes by evaluating representative cells. For a ranked dyad, a nonempty argument frame contributes its first actual cell, including when the other frame is empty. An empty argument frame contributes a fill cell. Its evaluation can report a domain error. Shaped results own their storage, and windows can materialize intermediate cells. Dyadic dot supports rank-zero cell verbs, including multiplication for vector and matrix products. The determinant monad is outside the supported subset.

The locked Mojo 1.1.0 toolchain passed the full test suite, demo, and compiled-package smoke tests on macOS arm64 and in Ubuntu 24.04 x86-64 under Docker Desktop emulation on Apple M4. The Linux run included the linked parser control and 46 expected compilation failures. The [hosted native Ubuntu suite](https://github.com/davidmashburn/mojj/actions/runs/44793497240) also passed. The [native square SIMD trial](https://github.com/davidmashburn/mojj/actions/runs/44794466778) measured public square and RMS calls on one hosted x86-64 runner.

## Reference execution

The reference corpus contains 142 expectations against pinned J 9.6.3 for macOS arm64 and Linux x86-64. It compares every result axis, checks integer and Boolean values exactly, and records dtype differences separately. It exercises vector and matrix products, zero-length axes, negative windows, prefix frame agreement, shape errors, and fixed-count repetition. Expected differences cover checked integer overflow, complex-producing square root, zero over zero and the empty mean. See the [cases and reproduction command](../tests/reference/README.md).

The [historical performance report](../tests/reference/RESULTS.md) used the original 33 fixtures. J is a development reference and is independent of the library runtime.
