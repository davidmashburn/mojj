# Independent row lookups into counted copy

This experiment asks for selected atoms of a logically copied array without materializing its whole result. It compares three reusable lookup representations. Each request independently supplies a result row; a deterministic trailing offset selects one atom from that row. No request inherits a source cursor from the previous request.

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src -I tests/trials/copy-reference tests/trials/copy-lookup/run.mojo
```

The runner imports the stable reference pair's control admission, result-shape derivation and item-map guard. These preserve Bool/integer/tolerant Float64 counts, scalar count/source extension, validation order and checked sizes. Every batch validates controls and the logical output size before considering the query count. Invalid controls therefore fail even with zero requests. The result type is the source type. Malformed noun storage is outside the domain.

## Metadata and query work

Let `C` be stored control length, `T` copied rows, `I` effective source items and `Q` independent requests. All plans retain the input, converted controls and output shape. They allocate no copied result. For a nonempty logical result:

| Plan | Preprocessing beyond shared validation | Each vector-count lookup |
| --- | --- | --- |
| Direct item map | Emit `T` source-item indices, in `O(I+T)` work. | One indexed load; zero endpoint comparisons. |
| Prefix + upper bound | Emit `C` cumulative endpoints in `O(C)` work. | Binary search for the first endpoint greater than the requested row, `O(log(C+1))` endpoint comparisons. |
| Count scan | No metadata; retain the admitted counts. | Restart the cumulative sum at zero and scan until its endpoint exceeds the requested row, at most `C` endpoint comparisons. |

For scalar counts, prefix and scan plans use `row // count`, retaining no endpoints and doing no endpoint comparison. The direct-map implementation still expands its map. A scalar source always picks atom zero; these particular implementations still perform their chosen mapping work for vector counts. These are explicit implementation choices, not metadata requirements inherent to a list or coordinate core. Either core could express a different representation, scalar shortcut or preprocessing policy.

The counters separate **metadata entries written during preprocessing** from **endpoint comparisons during requests**. They exclude shared conversion/sign/overflow/shape checks, search-loop conditions, bounds checks, divisions, index loads, trailing-address arithmetic, scalar noun creation and allocator behavior. Thus the counters are exact for the named events, not runtime, total instruction counts or allocation measurements. A zero-atom logical result skips map/prefix construction before any leading-item iteration.

## Deterministic query sets

The vector counts are `0 0 8 0 2 0 0 6 0 0 0 2 0 14 0 0`, totaling 32 rows and containing many equal cumulative endpoints. Source shape is `16 4` with distinct Int64 atoms. The scalar-count fixture uses count 7 and the same source, totaling 112 rows. The scalar-source fixture uses the vector counts with Float64 `-0.0`, checking signed-zero bits.

Each fixture uses 64 requests. Monotone request `i` is the pair `(floor(i*T/64), i mod cell_width)`. Scattered request `i` is the **whole pair** at monotone position `(17*i+5) mod 64`; this permutes exactly the same atom-request multiset because 17 is coprime to 64. Requests are not deduplicated. Each plan builds metadata once per 64-request batch. Changing request order cannot change these stateless plans' comparison totals. A cursor could amortize work across a known sorted batch; such state is not carried across the independent requests here.

On December 16, 2026 at revision `ca8e4216b8767beebf11a840fdca5b86a52f9a3f`, Mojo `1.1.0 (8189361e)`, the warning-free replay passed all 1,152 feasible native-oracle atom checks (three fixtures × two orders × three plans × 64 requests), eight huge logical Bool checks, three valid empty batches, and five invalid-control fixtures for all plans and native. Accepted atom checks compare dtype and exact value bits. The invalid controls match diagnostic text.

Each entry below is **preprocessing metadata writes / query endpoint comparisons** for one 64-request batch. Every published absolute total is asserted separately for both orders; equality between orders alone is insufficient. The huge and empty fixtures also assert zero writes and zero endpoint comparisons.

| Fixture | Direct map | Prefix | Scan |
| --- | ---: | ---: | ---: |
| Duplicate endpoints | 32 / 0 | 16 / 256 | 0 / 604 |
| Scalar count | 112 / 0 | 0 / 0 | 0 / 0 |
| Scalar source with vector counts | 32 / 0 | 16 / 256 | 0 / 604 |

The source-item map pays preprocessing proportional to copied rows and then avoids endpoint tests. The prefix plan reduces those tests relative to scanning on this fixture, while scanning avoids extra metadata. These observations support a workload-dependent choice for independent requests, rather than extending the whole-output streaming result to random access. Confidence is high in these finite values and counted events. Different count distributions, query multisets, scalar shortcuts or a different representation could change the tradeoff; runtime rankings require separate measurements.

## Huge logical Bool case and limits

The source is Bool `1 0`, with scalar count `h = Int.MAX // 2`, giving `2*h` logical rows. Only rows `0`, `h-1`, `h`, and `2*h-1` are queried. Expected atoms are `1 1 0 0`. Prefix and scan plans use the scalar quotient and source pick; no large metadata or output is allocated. The direct-map implementation rejects its `T` Int metadata byte bound before any map write. Native `Copy` is **never called** for this huge logical output. The expected four atoms follow directly from the two repeated source-item intervals; finite native agreement on smaller inputs is separate evidence.

Five invalid-control fixtures cover fractional admission, negative counts on an empty atom domain, mismatched count/item lengths, scalar total overflow and vector sum overflow. Each must reject with zero queries in all plans and match the native diagnostic. A valid `Int.MAX 0` empty Bool shape exercises size-before-work in all three plans with no requests.

The service returns selected atoms, not a `Verb`, expression or noun with the copied result's storage. It does not establish whole-verb substitution, modifier behavior, descriptions, identities, primitive necessity or public API design. The eager map's bound is a property of this representation; it does not establish a limitation of the list-based core. No production code, baseline reference or lowering experiment is changed. Full project suites and wall-clock/allocator benchmarks are skipped.
