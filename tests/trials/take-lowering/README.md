# Rectangular take by contiguous spans

The original experiment lowered the coordinate rule for signed take to row spans. The [baseline reference models](../take-reference/README.md) remain independent. [Native integration](#native-integration) describes the subsequent change to take and drop. The reference core explains which atom belongs at each coordinate; the lowering chooses how to copy those atoms. It uses the baseline count admission, scalar extension, shape, sign, infinity and output-byte rules unchanged.

## Algorithm and bounded argument

Allocate the result in the source dtype and initialize it to false, Int64 zero or positive Float64 zero. For effective rank `r>0`, call the final result extent `w`, final source extent `s`, and signed final-axis offset `o`. The valid interval of result digits is

```text
left = max(0, -o)
end = min(w, s-o)
copied = max(0, end-left)
```

For each result coordinate on the other `r-1` axes, map those outer coordinates with their signed offsets. If any mapped coordinate is outside the source, leave the row filled. Otherwise compute that source row's address and copy `copied` consecutive typed atoms, starting at source final-axis coordinate `left+o`, to result final-axis coordinate `left`. Leading and trailing padding retain the initialized fill. The implementation dispatches on dtype once per span and copies raw typed list elements without creating scalar nouns. [Executable lowering](lowering.mojo)

Every copied final digit satisfies both `0<=q<w` and `0<=q+o<s` by intersection of these intervals. Every skipped final digit violates a source bound, so fill is correct. Outer bounds are checked before any row-address multiplication. Only after they pass does row-major linearization run; its partial addresses are bounded by the valid nonempty source atom count. The final source digit is added as `(left+o)` before combining it with the row address, avoiding an unnecessarily large intermediate sum during negative overfill. Output destination spans are disjoint, lie within their row and preserve row-major order. Their union is exactly the in-bounds result domain.

Rank-zero output copies the source scalar. A zero result atom count returns its typed shape without reading source data. An empty source returns the initialized result before any source address calculation; this matters for source shape `(Int.MAX,2,0)` taken with `[-1,-1,-1]`. Scalar extension uses singleton source axes, so its only possible copied span has length one and retains the scalar's bits.

Let `M` be result atoms, `F=M/w` result rows for a nonempty nonscalar result, `K<=M` copied atoms and `r` effective rank. Shape preparation takes O(r+k) work for `k` controls. Output initialization is O(M), row preparation is O(rF), and copying is O(K), for total O(M+rF). Scratch storage is O(r), excluding the O(M) output and shared rank assembly. No atom-address array is materialized. When `w=1`, the O(rM) coordinate bound remains; long final-axis spans amortize coordinate work across the row. These are bounds from the loops, not an allocation profiler or formal proof assistant.

## Original verification and measurement

Run from the repository root with the pinned Mojo 1.1.0 environment:

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src -I tests/trials/take-reference tests/trials/take-lowering/checks.mojo
```

The runner reuses the baseline exact shape/dtype/atom-bit comparator and checks the lowering against both native take and the coordinate definition. It sweeps the same 6,560 controls over eight sources, including two floating NaN bit patterns, signed zeros, Int64 extrema and typed empties. Seven explicit anchors cover positive and negative padding, scalar extension, multiaxis overfill, positive-zero float fill and scalar identity. Twenty boundary cases cover signed infinity, tolerant conversion, error order, checked extents and byte counts, huge empty siblings and rank 65. Seven frame cases and one insertion case exercise shared rank assembly.

On revision `ca8e421`, the final post-edit run passed all **6,560** sweep cases: **3,482** acceptances matched shape, dtype and atom bits, and **3,078** rejections matched diagnostic text. All seven anchors, 20 boundary cases, seven frame cases and the insertion case passed. No baseline file was changed for this experiment.

The benchmark compares list, coordinate, span and native implementations on the same row-major `(128,256)` Int64 source. Interior counts `[96,-192]` produce `(96,192)` with 18,432 copied atoms. Padded counts `[-160,320]` produce `(160,320)` with 32 leading fill rows and 64 trailing fill atoms per valid row; 32,768 of 51,200 result atoms are copied. Each batch averages seven full calls and consumes a result atom from the middle. Four batches rotate each implementation through every execution position. Exact output agreement is checked before timing.

On Apple M4, Darwin arm64, Mojo 1.1.0 (`8189361e`), the final run produced these nanoseconds per call. Other host activity was not isolated.

| Shape/control | Batch | List | Coordinate | Span | Native |
| --- | ---: | ---: | ---: | ---: | ---: |
| Interior `[96,-192]` | 1 | 285,142 | 476,428 | 29,571 | 355,000 |
| Interior `[96,-192]` | 2 | 285,142 | 473,142 | 29,714 | 333,571 |
| Interior `[96,-192]` | 3 | 308,857 | 519,428 | 29,571 | 361,571 |
| Interior `[96,-192]` | 4 | 314,571 | 496,142 | 29,714 | 368,285 |
| Padded `[-160,320]` | 1 | 719,142 | 1,167,142 | 59,000 | 881,000 |
| Padded `[-160,320]` | 2 | 717,142 | 1,147,857 | 56,571 | 878,857 |
| Padded `[-160,320]` | 3 | 749,142 | 1,192,000 | 52,142 | 804,285 |
| Padded `[-160,320]` | 4 | 733,571 | 1,176,714 | 57,571 | 874,714 |

The span implementation is faster than all three alternatives in each measured batch. This supports keeping the coordinate rule as a specification while choosing a separate span schedule for rectangular take execution on these fixtures. It establishes no automatic optimization and does not compare larger array cores or complete applications.

The list's last expansion holds 96+18,432 addresses on the interior case (148,224 bytes of Int payload), or 160+51,200 on the padded case (410,880 bytes). The coordinate implementation holds four coordinate integers (32 bytes). The span implementation holds two outer-coordinate integers (16 bytes), in addition to shared shape/control metadata. All implementations materialize the result; the span implementation initializes the whole output before overwriting valid positions. These calculated payload sizes exclude list capacity and allocator overhead.

Any measured difference includes both span-level coordinate work and the use of typed storage initialization/copying instead of per-atom noun construction. It does not isolate their individual contributions. Results cover these two shapes and this host only. Performance on other dtypes, narrow rows, other ranks, other hosts and allocation regimes remains unmeasured. The experimental verb is dyadic only and has its own description, so the baseline public-substitution limits still apply. Full core test/demo/package suites were skipped for this research-only directory.

## Native integration

At `d16f8e5`, [the native slice loop](../../../src/mojj/arrays.mojo) uses
the final-axis intersection above for take and drop. It validates owned
storage before copying spans and shares the typed block writer with NumPy
join. Count admission, rank handling and verb descriptions stay with the
existing public words. The independent list and coordinate implementations
remain useful oracles after this change.

On December 17 the take reference sweep again matched all 3,482 accepted
results and 3,078 rejections. [Array tests](../../test_arrays.mojo) also
checked 693 signed three-axis drops against explicit retained coordinates,
along with signed zero, a NaN payload, independent result storage, scalar
extension, a huge empty shape and malformed storage.

For a before/after comparison, build `checks.mojo` with the flags above
against `src` at each revision. Run the executables in six pairs, alternating
which goes first. Each cell below summarizes 24 batch averages from the
native column (four batches per process, seven calls per batch). Values are
microseconds per call on Apple M4, Darwin arm64, Mojo 1.1.0 (`8189361e`).

| Int64 counts | Baseline `1906bb0` median (range) | Spans `d16f8e5` median (range) |
| --- | ---: | ---: |
| Interior `[96,-192]` | 797.6 (488.4–2,782.7) | 8.2 (7.1–12.3) |
| Padded `[-160,320]` | 1,705.8 (1,136.4–6,257.0) | 18.0 (13.9–1,176.1) |

Other compiler and test processes were active. The ranges show substantial
scheduling noise, especially on the padded case. The lower medians apply
only to these two wide-row fixtures. This comparison does not measure
drop, narrow rows, other dtypes or end-to-end applications.

## Narrow rows and drop

On December 21, [slices.mojo](slices.mojo) compared the public take and
drop implementations at `1906bb0` and `03d924ce`. Both binaries check the
shape, dtype and every output atom against explicit coordinates before
timing a batch. Each source has 32,768 atoms and either 4 or 256 columns.
Interior take retains the first three quarters of the rows and the last
three quarters of the columns. Drop removes the complementary edges.
Padded take adds a quarter of the source height above and a quarter of
the width on the right, filling both regions with zero.

The cells give median microseconds per call **before → after** across
12 pairs on Apple M4, macOS arm64, Mojo 1.1.0. Each process times seven
calls per case, including result construction and reading one atom per
call. The comparison alternates which binary goes first. The span loop
had the lower batch average in all 12 pairs for each of the 18 cases.

| Dtype | Columns | Interior take | Padded take | Drop |
| --- | ---: | ---: | ---: | ---: |
| Bool | 4 | 235.3 → 35.1 | 662.4 → 63.2 | 240.9 → 36.1 |
| Bool | 256 | 235.0 → 7.3 | 671.5 → 18.4 | 236.0 → 7.3 |
| Int64 | 4 | 248.4 → 82.4 | 684.6 → 46.7 | 245.1 → 79.5 |
| Int64 | 256 | 246.6 → 6.8 | 699.1 → 12.5 | 247.0 → 6.8 |
| Float64 | 4 | 233.7 → 80.4 | 669.0 → 49.8 | 232.7 → 82.1 |
| Float64 | 256 | 235.4 → 6.6 | 695.6 → 11.6 | 236.1 → 6.7 |

Narrow rows leave less contiguous data per copy. For example, Int64
interior take took about 82 µs on four columns and 7 µs on 256 columns
with the span loop. These measurements cover two-dimensional owned
arrays on a shared host. They do not isolate scheduling effects or
predict other ranks or end-to-end workloads.

To reproduce from the repository root, use a fresh temporary directory.
[compare.py](compare.py) emits the paired nanoseconds as CSV on stdout
and per-case medians and win counts on stderr.

```sh
work=$(mktemp -d)
trial=tests/trials/take-lowering
for rev in 1906bb0 03d924ce; do
    mkdir "$work/$rev"
    git archive "$rev" src | tar -x -C "$work/$rev"
    pixi run mojo build -O3 --fp-mode contract=off -I "$work/$rev/src" \
        "$trial/slices.mojo" -o "$work/$rev/probe"
done
python3 "$trial/compare.py" "$work/1906bb0/probe" "$work/03d924ce/probe" > "$work/pairs.csv"
```
