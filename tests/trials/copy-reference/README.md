# Counted copy from two executable array cores

The list definition repeats source-item indices, then picks their ravelled atoms. The coordinate definition locates each result row in the cumulative-count intervals, then preserves its remaining coordinates. Both definitions compute their own output shape and map in [models.mojo](models.mojo); production `Copy` is used only by [run.mojo](run.mojo) as an oracle.

## Shared domain and rules

The dyad accepts well-formed, dense Bool, Int64 and Float64 nouns. A scalar count repeats every leading-axis item; a vector supplies one count per item. A scalar source extends to the length of a count vector. A scalar source with a scalar count behaves as one item. A singleton vector count does **not** extend to multiple source items. The result preserves source dtype and trailing dimensions; its leading dimension is the count total. Scalar sources produce vectors, including typed empty vectors.

Both definitions admit the same host-language operations: integers and checked arithmetic, comparisons, conditionals, counted loops, a binary-search while loop, typed growable lists (including length zero), indexing and amendment, source shape/type access, atom pick, and typed output construction. Row-major coordinate iteration and flat atom pick are implemented explicitly. There is no host-supplied output shape, item map, fill decision or count prefix fixture. The validation and shape helper is shared source code, not an unexplained core primitive.

Imported Mojj dependencies are `_integer_control` (Bool/integer admission and Mojj's tolerant finite Float64-to-integer conversion), `_checked_add` (checked count sum), `_output_size` and `shape_size` (shape and byte-size validation), `_empty`, `_append_atom`, `Noun` and `Verb`. `Rank` is a shared assembly rule used by the test adapters. No native copy, gather, reshape or coordinate kernel is called by a definition. A final `set_shape` preserves atom count and order.

All controls are converted before length agreement is checked. Agreement precedes negative-count and ordered-sum checks. Scalar multiplication uses Int128 and a separate range diagnostic. Output shape and storage guards run before any atom is emitted. A zero extent makes the atom domain empty even when other extent products would overflow; leading count overflow is still rejected before that observation. Malformed storage is outside this study's domain; native `Copy` does not share transpose's explicit storage-validation prepass.

## Paired definitions and argument

Let `c[i]` be the effective nonnegative count for source item `i`, `T = sum(c)`, and `K` the number of atoms in one trailing cell. For a scalar source, every effective source item denotes the same atom.

| Definition | Shape and atom rule | Additional materialization |
| --- | --- | --- |
| List | Set the leading extent to `T`. Append source item `i` to an index list `c[i]` times. For each listed item, pick its `K` contiguous atoms and reshape to the computed shape. | `T` Int item indices on nonempty output. |
| Coordinate | Use the same computed shape. For output coordinate `(q, tail...)`, find the first cumulative endpoint strictly greater than `q`; replace the leading coordinate with that item's index. Scalar counts use `q // count`. A scalar source picks its sole atom. | At most `C` cumulative endpoints and two coordinate lists. |

The endpoints form monotone half-open intervals. Zero counts create empty intervals. Every `q` in `[0, T)` belongs to exactly one nonempty interval, and the expanded list contains that same source item at `q`. Both rules then pick the same trailing atom in row-major order. The scalar-count quotient expresses the equal-width intervals. The scalar-source rule picks atom zero. If any output extent is zero, neither definition evaluates an atom rule or builds an item map/prefix list. These facts establish the value argument within the domain and representable temporary storage; the replay supplies finite boundary evidence rather than a global proof.

The first fixture is `2 0 1 copy iota(3 2)`, with exact shape `3 2` and ravel `0 1 0 1 4 5`. Other authored anchors cover scalar-count extension (`2 copy 10 20` gives `10 10 20 20`), scalar-source extension (`2 0 1 copy 7` gives `7 7 7`), an empty count vector with a scalar source, and zero repetition preserving a matrix's trailing extent.

## Replay and limits

Run from the repository root with the pinned Mojo 1.1.0 toolchain:

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src tests/trials/copy-reference/run.mojo
```

The replay compares acceptance/diagnostic or exact shape, dtype and atom bits, including signed zeros, signaling/quiet NaN payloads, infinities and Int64 endpoints. It enumerates all count vectors of lengths zero through three over `-1..3`, plus scalar counts over that range, for eight source nouns. Separate fixtures cover Bool counts, tolerant Float64 counts, fractional/nonfinite rejection, conversion versus length/sign error order, sum and multiplication overflow, shape and byte-size overflow, and enormous zero-atom shapes. It also exercises framed rank application, mismatched frames and insertion.

On December 16, 2026 at repository revision `ca8e4216b8767beebf11a840fdca5b86a52f9a3f`, Mojo `1.1.0 (8189361e)`, the replay passed: 1,288 sweep cases (439 accepted and 849 rejected), five expected-value anchors, 19 boundary comparisons, five rank comparisons, the list-map storage preflight, two Insert cases per candidate and the monad/description counterexamples. Successful results matched shape, dtype and atom bits; rejected results matched diagnostic text. The full project, demo and package-smoke suites were skipped for this research-only addition. No production source changed.

The dyadic value claim does not establish full public substitution. Executable counterexamples record that native `Copy.monad(7)` gives `1`, while these intentionally dyadic reference cells reject monadic use; their descriptions also differ from `"copy"`. The adapters pass the focused rank and Insert contexts above. Parser depth, general phrase descriptions, every modifier context and malformed-storage behavior are not established.

## Bounded costs

Let `C` be stored control length, `I` effective source-item count, `R` result rank, `T` result-item count and `N = T*K` result-atom count. Count admission and shape derivation cost `O(C + R)` for both models. List construction costs `O(I + T + N)` more on nonempty output, with `T` Int indices plus the `N`-atom output. Coordinate construction costs `O(C + N*(R + log(C+1)))` more for vector counts, with `C` Int endpoints, `O(R)` coordinate scratch and the output. Scalar counts remove the prefix search. Empty domains skip the item/prefix/coordinate allocation and emission work, beyond controls and shape.

For source shape `3 2` and counts `2 0 1`, both emit six atoms. The list allocates three item indices; the coordinate model allocates three endpoints plus two rank-two coordinate lists. For a `1` Bool source and scalar count `1024`, the list holds 1024 Int indices; the coordinate model holds no endpoints and two rank-one coordinates. These are derived logical sizes, not measured allocator peaks or runtime results.

The list candidate has an additional checked bound `T <= Int.MAX // sizeof(Int)` when `N > 0`. An Int64/Float64 output already implies that bound; a small-cell Bool output need not. The first separating scalar Bool count is `Int.MAX // sizeof(Int) + 1`: the list preflight rejects its index storage although the coordinate model's output-byte preflight accepts the logical shape. Only the index-guard rejection is executed directly; enormous competing allocations are deliberately unattempted. This is a representational bound, not measured evidence that an allocator could realize either enormous noun.

No runtime or allocation benchmark was run, and no automatic optimization, speedup, production-kernel replacement or minimum primitive-count claim follows. Shared loops, conditions, typed construction, admitted numeric rules and rank assembly must be counted before comparing either model with a restricted phrase language.
