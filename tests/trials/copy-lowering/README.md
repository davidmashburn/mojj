# Counted-copy execution experiments

This separate experiment keeps [the reference pair](../copy-reference/README.md) unchanged and compares four explicitly authored implementations with production `Copy`. It is a lowering study over well-formed dense Bool, Int64 and Float64 nouns, not a proposal to replace the production kernel.

Run from the repository root with the pinned environment:

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src -I tests/trials/copy-reference tests/trials/copy-lowering/run.mojo
```

`lowerings.mojo` imports the reference control admission, output-shape derivation, list expansion and coordinate binary search through the second include path. The added alternatives use the same admission, checked totals, scalar extension, typed output and storage preflights. Every implementation checks the output atom count before visiting effective source items or constructing a map. Huge zero-atom shapes therefore require no iteration over their leading extent.

| Candidate | How output rows find their source | Additional logical scratch |
| --- | --- | --- |
| Expansion | Expand each source index by its count, then emit its trailing cell. | `T` Int source indices and `R-1` tail extents. |
| Upper bound | For every output atom, binary-search cumulative endpoints for the row and flatten its mapped coordinate. | `C` Int endpoints for vector counts plus result/source coordinate lists. |
| Cursor | Visit result rows monotonically; advance over exhausted or zero count intervals and emit one whole trailing cell. | `R-1` tail extents and constant scalar state. |
| Forward | Visit source items, repetitions and trailing atoms in nested order. | `R-1` tail extents and constant scalar state. |

All candidates additionally retain the admitted controls, result dimensions and typed output. `C` is stored control length, `T` output rows and `R` output rank. Logical scratch counts exclude list capacity rounding, allocator metadata, temporary scalar nouns and compiler transformations. They are derived sizes; allocation peaks were not measured. The cursor avoids binary search because counted copy preserves source-item order. Zero counts only advance its source cursor. The forward emitter avoids inverse lookup entirely. Both are `O(C + R + I + T + N)` in the nonempty domain, including admitted controls and effective source items `I`; a scalar source may make `I=C`. No prefix or expanded item map is needed.

## Named inputs and modeled scratch

All nonempty timing inputs have Int64 source and output. The empty case is Bool. The following counts are extra Int slots beyond the shared controls, dimensions and output; constant scalar variables are omitted.

| Input | Counts / source | Result rows / atoms | Expansion | Upper bound | Cursor / forward |
| --- | --- | ---: | ---: | ---: | ---: |
| `sparse-512x1` | Length 512; one at each multiple of 64, otherwise zero; source `512 1`. | 8 / 8 | 9 | 516 | 1 |
| `expanded-128x1` | Length 128, all 32; source `128 1`. | 4096 / 4096 | 4097 | 132 | 1 |
| `wide-128x128` | Length 128; two at even indices, otherwise zero; source `128 128`. | 128 / 16384 | 129 | 132 | 1 |
| `scalar-count-256x4` | Scalar 4; source `256 4`. | 1024 / 4096 | 1025 | 4 | 1 |
| `scalar-source-512` | Length 512; 32 at each multiple of 64, otherwise zero; scalar source 7. | 256 / 256 | 256 | 513 | 0 |
| `empty-huge-leading` | Scalar 1; empty source `Int.MAX 0 2`. | `Int.MAX` / 0 | 0 | 0 | 0 |

The upper-bound implementation deliberately remains the coordinate reference definition, including binary search per **atom**. A compiler might hoist lookup to a row, but this experiment makes no claim that it does. Its scalar-source path still builds the endpoint list even though its atom rule always picks the scalar; the table includes those endpoints.

## Verification and wall-clock samples

The replay enumerates all vector counts of lengths zero through three over `-1..3` plus scalar counts over that range, on six source nouns, then adds an explicit sparse duplicate-endpoint fixture. All four implementations compare exact shape, dtype, atom bits or diagnostic text against production. Each named timing input is also compared before measurement. Coverage includes scalar extension, empty source cells, Bool data, signed zero, and signaling/quiet NaN payloads. It does not claim public phrase substitution or general error behavior beyond the shared reference-domain admission.

On December 16, 2026, at `ca8e4216b8767beebf11a840fdca5b86a52f9a3f`, Apple M4, Mojo `1.1.0 (8189361e)`, the final warning-free replay passed 967 exact value/error cases across all four lowerings, plus exact comparisons on the six timing inputs. The ranges below span the three batch means in nanoseconds per call; they are not confidence intervals.

| Input | Expansion | Upper bound | Cursor | Forward | Native |
| --- | ---: | ---: | ---: | ---: | ---: |
| `sparse-512x1` | 6,222–8,000 | 6,777–7,111 | 6,111–6,333 | 6,777–7,111 | 6,555 |
| `expanded-128x1` | 66,222–66,333 | 150,333–151,666 | 73,333–75,555 | 69,444–72,888 | 78,555–79,777 |
| `wide-128x128` | 247,777–258,777 | 548,555–560,444 | 253,444–264,666 | 265,333–270,777 | 275,111–279,888 |
| `scalar-count-256x4` | 63,333–63,444 | 99,222–103,555 | 65,777–65,888 | 66,555–71,888 | 73,000–73,333 |
| `scalar-source-512` | 11,222–11,444 | 11,777–11,888 | 11,444–11,666 | 11,888–12,000 | 12,444–12,555 |
| `empty-huge-leading` | 222 | 222 | 222 | 222–333 | 222 |

The sampled upper-bound implementation costs more than the other candidates on the expanded and wide inputs. A smaller logical scratch requirement does not uniformly imply lower elapsed time: expansion's extra item map accompanies the lowest sampled times on several inputs. The empty-shaped case completes without leading-axis work in every implementation. Confidence is high in these finite replay outcomes and low in extrapolating a runtime ranking to other sizes, types, systems or compiler versions; allocator measurements, larger randomized batches or a row-hoisted coordinate implementation could change the execution recommendation.

Each sample is the mean wall-clock nanoseconds of nine complete dyadic calls, including validation, allocation and result destruction. The sink reads result size/rank and the last atom when present. Each candidate runs a nine-call warmup; three measured batches rotate candidate order. Native Copy uses `with_shape`, whose source copies the output noun before assigning its shape. The candidates call `set_shape` on their existing output. Comparisons with native therefore include result construction as well as traversal. Compiled copy and allocation counts were not measured. The samples are local observations with no allocation instrumentation or statistical confidence interval. They cover these inputs and implementations only. Full project suites, package smoke and production changes are outside this experiment.
