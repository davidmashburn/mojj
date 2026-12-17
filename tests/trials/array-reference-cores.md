# Comparing list and coordinate definitions

**Use coordinate tabulation to specify dense reindexing and typed padding. Keep ordered item construction available for counted copy, and specify reduction in terms of whole-item right folds.** These choices make distinct observable rules explicit. The available measurements cover particular traversals and fixtures, so the recommendation concerns the reference language.

Mojj revision `ca8e421`, Mojo 1.1.0 (`8189361e`). The question is which operations make a transformation easy to specify and check. A reference equation can identify the source of an atom even when the production kernel uses a different traversal.

## Common language and observations

Both definitions may inspect dtype and shape, compare integers, branch, and iterate over finite index ranges. Both may construct and index lists of axis metadata. These permissions matter. A prefix sum of copy counts, for example, is a computed list of metadata with a construction and storage cost. Neither model gets that sum from its oracle.

A dense noun carries a shape and one of Bool, Int64 or Float64. Shape () contains one atom. An extent of zero makes the product zero even if a product of other extents would overflow. Negative extents are invalid. Nonempty shape products and requested output byte sizes must fit the applicable representation. Resource limits depend on the intermediates a particular definition constructs.

The list model reads flat atoms, builds a typed list and gives the result its same-count shape. The coordinate model tabulates a typed output in row-major order and reads a source atom by coordinate. An empty output visits zero sites. Admission, identity selection and result dtype may still require work before enumeration. Rank adapters, when used, supply prototype evaluation, cell agreement and result assembly. A cell equation alone does not implement these services. Each operation must specify which errors can occur before the first atom is visited.

Compare acceptance, error text where tested, dtype, shape and atom bits. Floating-point equality would hide the sign of zero and would reject matching NaN payloads. A right fold starts with the final item and applies each preceding item on the left. Empty-axis identity lookup depends on the verb. Dtype changes, including Bool promotion, depend on how many dyads actually execute and on their semantics.

### Dependency inventory

Read these as capabilities of the Mojo reference language. Counts depend on the granularity of the inventory. For this comparison there are seven shared families:

1. Numeric literals, scalar arithmetic, comparisons and checked extent/count arithmetic.
2. Rank, shape and dtype inspection, including typed empties.
3. Finite iteration, conditional branches and early errors.
4. Indexed, mutable integer/Bool metadata lists, including their allocation and append.
5. Admission and diagnostics, including conversion of numeric controls where the operation accepts them.
6. Typed atom operations, fill, promotion, and the reduction verb's identity and ordered dyad.
7. Cell agreement, prototype evaluation and assembly in the experiments that call a rank adapter.

The list side adds flat atom access, typed list construction/append and same-count reshape. The coordinate side adds typed tabulation and coordinate lookup. Its Mojo implementation uses a flat buffer and an odometer to realize those abstractions. Likewise, the list implementations can derive a coordinate from a flat offset. Counting implementation loops as additional primitives on one side alone would bias the comparison. In particular, item ranges, prefix tables, fill predicates and address maps are derived in the definitions and their execution costs remain visible.

## Decision evidence

| Operation | What distinguishes the definitions | Evidence |
| --- | --- | --- |
| Dyadic transpose | Inverting an axis permutation names one source coordinate. The list expansion materializes a machine integer per final offset. | [Definitions, argument and fixtures](transpose-reference/README.md). Independently replayed 1,788 signed controls, 326 ordered subsets, four anchors, 15 boundaries, seven framed cases and two insertions. |
| Take | Padding requires a value outside the image of source lookup. A typed fill can be selected without reading the source. | [Signed take](take-reference/README.md) matched 6,560 controls, including 3,078 rejections. Taking −3 from scalar Float64 negative zero gives two positive fill zeros followed by the original negative zero. |
| Reverse | Leading-axis reflection preserves the trailing item. Traversing whole items backward can keep the atoms within each item in order. | [Ranked reverse](reverse-reference/README.md) matched 4,779 cell-rank applications over 1,023 sources, including exact-bit involution checks. |
| Counted copy | Forward construction emits each item its count of times. Inverse lookup must locate a source interval, skipping zero-length intervals. | [Counted copy](copy-reference/README.md) matched 1,288 controls, with 439 acceptances. Counts [2,0,1] over three two-atom items select source rows [0,0,2]. |
| Reduction | A result site reads a sequence. The last item seeds each nonempty right fold. | [Four scalar dyads](reduction-reference/README.md) matched 2,744 cases and 13 anchors. For Float64 [1, 1e16, −1e16], right association gives 1 and left association gives 0. |

For transpose and take, a reader can answer “where did this atom come from?” by applying one inverse map, without enumerating earlier result atoms. Reverse also has a short inverse map, although visiting whole input items backward gives a direct sequential implementation. Counted copy reverses the tradeoff. Given counts and a source item, its output multiplicity is already known. Given an output coordinate, the reference must recover the item from cumulative counts or use division in the scalar-count case.

For reduction, even the correct right-associated value rule leaves a choice between finishing one lane before the next and applying each dyad to an entire row before moving to the preceding row. On the three Int64 rows [-1,2], [2,0], [4,0], native logarithm insertion reports the two infinite logarithms from column one. Both lane-first definitions instead reach the negative base in column zero. Ordered reduction within each lane is insufficient to preserve the first diagnostic. [Executable counterexample](reduction-reference/error_order.mojo)

## What two readers could predict

Two independent Sol readers received the same five probes. One read only the list definitions and their local helpers, the other only the coordinate definitions and their local helpers. Neither read the fixtures, oracle or commentary before responding. Both made the following predictions. Coordinates and flat offsets start at zero.

| Operation and probe | Nonempty prediction from both readers | Empty prediction from both readers |
| --- | --- | --- |
| Transpose `(2,3,4)` by `[-3,1]` | Order `[2,0,1]`, shape `(4,2,3)`. Output `(2,1,2)` reads source `(1,2,2)`, offset 22. | Source `(2,0,4)` gives `(4,2,0)` without a pick. |
| Take `[-3,-2]` from the `(2,3)` matrix containing 1 through 6 | Shape `(3,2)`. Output `(1,0)` reads source `(0,1)`, value 2. | Source `(0,3)` gives six typed zeros of shape `(3,2)`. |
| Leading reverse of `(2,3,2)` | Shape remains `(2,3,2)`. Output `(0,1,1)` reads source `(1,1,1)`, offset 9. | Shape `(2,0,2)` is preserved without a read. |
| Copy `(3,2)` with counts `[0,2,1]` | Shape `(3,2)`. Output `(2,1)` reads source `(2,1)`, offset 5. | Counts `[0,0,0]` give `(0,2)` without a pick. |
| Right subtract on axis 1 of `(2,3,4)` containing zero-based iota | Shape `(2,4)`. At `(1,2)`, `14 − (18 − 22) = 18`. | Source `(2,0,4)` requests the dyad's identity and, if available, repeats it eight times. |

Both readers needed the shared rules for axis normalization, signed-take alignment, typed fill, and identity lookup. Neither inferred the missing numeric identity or its dtype from the reduction definitions. A separate native-only runner confirmed all five designated atoms and all ten result shapes, including every take fill and the eight Int64 zeros supplied by Minus. Copy was explained in two different ways: the list reader expanded source items to `[1,1,2]`, while the coordinate reader selected the first cumulative endpoint strictly greater than the requested row from `[0,2,3]`. Both explanations predicted the boundary correctly. This was one reader per representation and one probe per operation. It supports the sufficiency of the stated rules on these probes. It gives no ranking of human readability or time to comprehension.

## What a smaller core would have to explain

Consider a language in which every result atom must be picked from the sole source, with no other atom-producing rule. By induction on the number of picks and rearrangements, every output value belongs to the set of source values. Taking two atoms from a singleton containing Int64 7 can produce [7,0]. That target violates the invariant. The restricted language therefore needs a way to obtain the fill value. An existing typed scalar literal or a numeric operation could supply it. This argument does not establish a dedicated padding primitive.

There is also an information requirement. Give a proposed atom constructor only the source shape and outcomes of valid atom reads. Empty Bool and Int64 vectors give it identical observations: one zero extent and no valid reads. Taking one atom from them must produce a Bool vector containing false and an Int64 vector containing zero, respectively. A deterministic rule using just those observations must give the same result on both. Correct construction therefore requires type information to reach the result, either explicitly or through a type-preserving operation such as “fill like this source.” This argument does not require a public dtype-inspection verb.

The same invariant distinguishes duplication from aggregation. Repetition can introduce another occurrence of a value without changing the set of values. Summing [2,3] produces 5 and requires a value-producing rule. A fold adds an order obligation as well as an arithmetic operation. Replacing it with parallel reassociation requires a separate justification for every affected dtype, exceptional value and error.

## How much the construction rules already buy

For dense shapes whose atom count fits, coordinate tabulation can be simulated with a typed append loop. Initialize one digit per axis to zero. Visit exactly the checked atom count, appending the body result and incrementing the digits from the last axis with carry. By induction, before visit `i` the digits are the mixed-radix representation of flat offset `i`. For a scalar this visits the empty tuple once. For an empty array it never divides by an extent or calls the body. Horner evaluation of a valid source coordinate gives its flat offset. This simulation needs O(rank) digit storage in addition to the output. A list of every output offset is a choice made by a particular derivation.

Conversely, a flat pick on a nonempty shape can be simulated by taking remainders and quotients from the last extent to the first and then performing coordinate lookup. Same-count reshape is tabulation in row-major order, using the output offset to recover the corresponding source coordinate. This argument covers pure value construction with already validated shapes. It does not move admission errors, identity lookup, allocation failures or body side effects across an empty-domain boundary.

One possible execution rule follows directly. If output-leading intervals in counted copy are visited in increasing order, retain a cursor on the first interval whose upper bound exceeds the current output row. Repeated endpoints describe empty intervals and are skipped. Each cursor advance consumes a source count, so total cursor movement is bounded by the number of counts. This replaces repeated independent inverse lookups with a forward pass only under ordered traversal. Independent single-site queries can instead reuse a prefix table. Validation of all controls must still occur before emitting any atoms.

## Value equivalence and verb substitution

The dyadic transpose reference already gives a concrete separation. Its `describe()` returns "transpose reference cell", while the production verb returns "transpose". On a scalar the native monad returns the transposed scalar, while the reference monad raises an experiment-specific error. These differences follow directly from the two method bodies. A passing dyadic sweep, even one including framed calls and insertion, cannot establish substitution for the whole verb. Preserving a word's other valence and its description is a separate requirement for any public change. The same issue arises when extracting take from head/take, counted copy from tally/copy, or reverse from reverse/rotate.

The public reverse experiment makes the distinction executable. Computing `(n−1)−iota(n)` and gathering those leading items uses five distinct billed leaves under the repository's counting rules. On a scalar it produces a one-item vector. Raveling the gathered result and restoring the source shape raises the bill to eight leaves and fixes the scalar case. The repaired parsed body matched 259 native results and 518 rank-context results. The authored CLI script also produced all 17 expected displays. For source shape `(Int.MAX,0)`, native reverse still succeeds on the empty noun while the phrase rejects the byte size of its Int64 iota before allocation. [Parsed reverse and its resource boundary](reverse-phrase/README.md)

## Scope of the decision

| Definition | List scratch beyond output and shared control metadata | Coordinate scratch beyond output and shared control metadata |
| --- | --- | --- |
| Transpose or signed take | O(number of output atoms + rank) for the implementations that expand offsets | O(rank) |
| Leading reverse | O(1) traversal state, with source shape supplied | O(rank) |
| Counted copy | O(number of output items + rank) | O(number of vector counts + rank), dropping the prefix table for a scalar count |
| Ordered reduction on a nonempty axis and frame | O(frame atom count + axis extent + rank) | O(rank) for lane-first evaluation of the four tested dyads |

Both columns exclude caller-owned nouns, rank assembly, allocator overhead and temporary scalar nouns. Output storage and error ordering can dominate the distinction. In particular, any implementation that uses an extra machine-integer offset for every Bool output can reach its own byte-count limit before the Bool result reaches its byte-count limit.

Confidence is high for the reproduced fixtures and for the restricted pick-only invariant. The reference-language recommendation is provisional. A comparison using the same compact phrase syntax for both models could change the readability result. A constructor that controls traversal and error order, or measured costs for a broader set of shapes, could change which execution strategies are appropriate. Full parser substitution and minimality remain open.

## Reproduce the comparison

From the repository root, run the following with the pinned Pixi environment. The per-operation reports give individual commands and expected summaries.

```sh
for op in transpose take reverse copy reduction; do
  pixi run mojo run --fp-mode contract=off -j 1 -I src \
    "tests/trials/${op}-reference/run.mojo" || exit 1
done
pixi run mojo run --fp-mode contract=off -j 1 -I src \
  tests/trials/reduction-reference/error_order.mojo
```

## What changed when traversal changed

Three executable lowerings separate the choice of definition from the choice of traversal.

- **Take.** Intersecting each final-axis row with the source gives one contiguous source span between padding regions. On the tested Apple M4, the implementation that initialized typed output and copied these spans averaged 29.6–29.7 µs per interior call and 52.1–59.0 µs per padded call across four batches. Before the [native span integration](take-lowering/README.md#native-integration), native take on those inputs averaged 333.6–368.3 µs and 804.3–881.0 µs respectively. Both address work and scalar boxing differ in this comparison. [Span definition and measurement protocol](take-lowering/README.md)
- **Counted copy.** A monotone cursor realizes the interval argument without storing an output-item map. Removing that map saves scratch but gave no uniform time advantage. For 128 rows of width 128, expansion averaged 248–259 µs per call, the cursor 253–265 µs, and binary search per atom 549–560 µs across three batches. All candidates produced the native bits. [Four traversals and six workloads](copy-lowering/README.md)
- **Reduction.** Gather each selected-axis cell in original frame order and apply the dyad to the whole accumulator cell. This preserves native logarithm error precedence without transposing the complete input. It also preserves homogeneous intermediate dtype: in a synthetic checked-add example, one column promotes the whole row to Float64 so that the next step succeeds. Each lane-first reference instead raises integer overflow. An implementation that only reorders scalar calls must still reconstruct that promotion boundary. [Whole-cell lowering and promotion fixture](reduction-lowering/README.md)

## Composing definitions and querying individual atoms

**Transpose followed by signed take** can build one result by composing the two inverse maps. Preparation must still validate the intermediate transpose. Duplicate axes on a matrix raise an error even when take requests zero atoms. An empty transposed source can also give a nonempty take result entirely filled in the source dtype. One fused tabulation matched sequential native execution on 5,990 controls, including 2,550 matching rejections. Native allocation of the intermediate remains a separate resource condition. [Fusion trial](reindex-fusion/README.md)

**Counted-copy lookup** has a different cost model when a caller requests isolated sites. On the same multiset of 64 result-row requests, an expanded index table wrote 32 metadata entries and used zero endpoint comparisons, a prefix table wrote 16 and used 256 comparisons, and a count scan wrote zero and used 604 comparisons. Reordering those requests left all three totals unchanged. Eight queries of a logically huge Bool result used the compact plans without allocating that result. These counts omit validation and do not measure elapsed time. [Lookup trial](copy-lookup/README.md)

**Signed take** benefits from two independent choices on the wide-row Int64 fixtures. Replacing boxed append with direct typed storage improved both traversals, and using spans improved both storage choices. With one output column there is no within-row coordinate work to amortize. At that width, typed spans and typed per-atom traversal had mixed ordering in the first run, while spans led in the second. [Four-way take experiment](take-traversal-cost/README.md)

The counted-copy mapping has a stronger result on unbounded natural numbers. For every list of counts and every query, indexing the expanded list of source indices gives the same optional result as finding the first cumulative endpoint above the query. Both return no index exactly when the query reaches or exceeds the sum of counts. Lean 4.36 checked the theorem including zero counts and duplicate endpoints. [Checked interval theorem](copy-interval-proof/README.md)

A second checked model uses the midpoint and both updates from the Mojo binary search. On monotone endpoints it returns the first endpoint strictly greater than the query, or the endpoint-array length when there is none. The link between the two results is the unique boundary: for a query inside the result, all earlier cumulative counts are at most the query and the selected cumulative count exceeds it. A zero count repeats an endpoint and adds no eligible row. This identifies the same source item under both specifications. The two proofs use separate representations of cumulative sums. Their cross-file correspondence and refinement to the compiled Mojo program have not been machine-checked. In the implementation, nonnegative counts and a checked total bound all prefixes; `lower ≤ middle < upper` bounds both midpoint updates. These are source arguments about representable machine integers. [Checked search-loop model](copy-search-proof/README.md)

**Whole-cell reduction also determines result shape.** Native append insertion over the leading axis of `(2,3)` concatenates its two rows into one length-six vector. Scalar-lane folding produces vector-valued intermediate results and the baseline constructor rejects them. On the zero-atom Bool source `(3,2,0)`, both schedules succeed, yet native produces `(6,0)` and the lane definitions retain `(2,0)`. The whole-cell lowering matched native in both cases. This is a public-verb witness outside the original four-dyad domain. [Shape-changing append fixtures](reduction-shape/checks.mojo)
