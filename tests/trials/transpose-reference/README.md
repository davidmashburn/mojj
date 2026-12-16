# What dyadic transpose needs from an array core

**For transpose, use the coordinate definition as the executable specification and keep the native kernel for execution.** Both candidates explain the sampled cell values. The coordinate rule also identifies the source of any single output atom directly and uses scratch space proportional to rank. The result depends on shared Mojj rules for typed empties, axis admission, and rank assembly. This experiment compares two possible reference cores for one operation. It establishes no reduction in Mojj’s billed primitive count.

## The two definitions

The scalar or vector left argument names axes to move to the end, in the specified order. Normalize negative controls relative to source rank. Append those normalized axes to the unselected axes, which retain their source order. Call the resulting list `order`. Output extent `i` is source extent `order[i]`.

| | How to produce the atoms | Extra structural operations used |
| --- | --- | --- |
| List | Begin with the single flat offset 0. For each output axis, expand each partial offset by adding each valid digit times that axis’s source stride. Pick the resulting offsets from the flat source, append the atoms to a typed list, and reshape it. | Flat pick, typed list construction/append, same-count reshape. Source strides are derived from shape. |
| Coordinate | Construct a typed array at the output shape. For each output coordinate `q`, set `p[order[i]] = q[i]` for every axis and return the source atom at `p`. An output shape with a zero extent visits no coordinates. A scalar visits the empty coordinate once. | Typed coordinate tabulation and coordinate pick. The model implements both with loops and shows the address calculation. |

Both get shape and dtype inspection, literals, indexed lists and amendment of axis metadata, bounded integer loops, arithmetic, comparisons, conditionals and errors. Both reuse Mojj’s owned-storage admission, tolerant integer conversion, checked shape size and rank adapter. The adapter supplies prefix frame agreement, fill, prototype evaluation and cell assembly. The oracle alone calls native transpose. Both models materialize their typed output. [Executable definitions](models.mojo)

For shape `(2,3,4)` and control `[-1,0]`, the order is `[1,2,0]` and the output shape is `(3,4,2)`. Output coordinate `(1,2,0)` takes source coordinate `(0,1,2)`, flat offset 6. More generally, every accepted order is a permutation. Its inverse gives exactly one source coordinate for each output coordinate, preserving all atom bits. For the list definition, after expanding the first *j* axes each offset is the sum of those *j* digits times their source strides, in output row-major order. At full rank that sum is the same address as the coordinate definition. Shape validation and the empty-domain check precede stride construction, so a zero extent can coexist with very large other extents.

## Native comparisons

Run from the repository root with the pinned environment.

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src tests/trials/transpose-reference/run.mojo
```

On revision `ca8e421`, the signed-control sweep compared each candidate with Mojj on **1,788** inputs. All **188** acceptances matched in shape, dtype and atom bits. All **1,600** rejections matched the native error text. For each of six sources the sweep used every control vector of length zero through three with entries from `-rank-1` through `rank`, inclusive. Sources included Int64 extrema, both signs of floating zero, two NaN bit patterns, infinities, and nonempty and empty Bool arrays. A separate acceptance sweep exercised all 326 ordered subsets of five axes on a nonconstant 48-atom source, including all 120 full permutations, alternating negative and nonnegative controls. Every result matched bit-for-bit. Four hand-computed anchors, 15 boundary cases, seven framed cases and two insertion cases also passed. [Fixtures and comparison](run.mojo)

Three observations affect what the core must specify.

- **Shape and type precede enumeration.** Moving axis zero of an empty `(0,2)` Bool matrix produces `(2,0)` Bool. A rank-65 empty with extents including `Int.MAX` and 2 also transposes successfully. Duplicate controls still raise an error on that empty.
- **Empty cells can assemble into a nonempty frame.** Apply controls 0 and 1 in separate cells to the same `(0,2)` Bool matrix. The two results have shapes `(2,0)` and `(0,2)`. Mojj pads each to `(2,2)` and returns `(2,2,2)` containing eight false atoms. A cell equation alone cannot predict that result without the assembly rule.
- **Validation order is observable.** With controls `[9.0,0.5]` on a matrix, the fractional control causes the integer-conversion error before the out-of-range axis is reported. When both nouns have malformed storage, the source error wins. Sharing Mojj’s admission and conversion functions makes those explicit dependencies of both models.

A blind reader (one gpt-6.1-sol agent) received only the definitions and two fixtures. It correctly predicted the signed partial example above and the typed empty, including that no source atom is read in the latter. It found the coordinate definition easier to trace because the list definition also required recovering stride order. This is one readability observation.

## Cost and scope

For rank *r*, control length *k* and *N* source atoms, shared axis preparation takes O(r + k) time and storage. The list definition’s expansion work is the sum of the nonempty output prefix products, up to O(rN), plus the final gather. At its largest expansion it keeps the prior and new lists live. It requires O(N) extra machine integers even for a Bool source and checks whether the final offset list fits in a signed byte count. The coordinate definition takes O(r) scratch and O(r) work per output atom in this implementation. The storage bounds exclude the source, output and shared rank assembly. Near-limit nonempty allocations were not attempted.

The benchmark transposes a row-major `32×32×32` Int64 array with scalar control 1. The output shape happens to be the same but the axis order is `[0,2,1]`. The benchmark first checks exact agreement, rotates execution order, and reads one result atom per call. It reports three batch averages of seven calls each. On this shape, the last list expansion holds 1,024 old and 32,768 new offsets, 264 KiB of integer payload. The coordinate vectors hold six integers, 48 bytes. These sizes follow from the loops and exclude allocator overhead.

On an Apple M4 running Mojo 1.1.0 (`8189361e`) on macOS arm64, the final run produced the following batch averages in nanoseconds per call. These timings cover only this shape, type and permutation.

| Batch | List | Coordinate | Native |
| --- | ---: | ---: | ---: |
| 1 | 489,142 | 894,857 | 27,857 |
| 2 | 480,142 | 895,285 | 27,428 |
| 3 | 485,714 | 892,285 | 29,000 |

The candidates are Mojo-hosted reference definitions. The host supplies loops, branches, list allocation and indexing. Their operation inventories cannot be compared numerically with the [staged Mojj phrase’s leaf bill](../primitive-basis/transpose-axis-order.md). The tests establish finite agreement for the dyad, with focused rank and insert coverage. Full phrase substitution, descriptions, all modifier contexts, general performance and a minimum primitive basis remain open.

The older 23-leaf staged cell on this revision was also attempted independently. Compiling its typed suite exceeded 300 seconds. An ahead-of-time replay of the CLI-generated Session calls for the authored fixture exceeded 240 seconds during compilation. Neither attempt produced a runtime comparison. The standard REPL transport and full project suites were skipped for this research-only change.
