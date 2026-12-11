# Integer oblique sums for polynomial multiplication

J5 in `origin/project-planning:plans/work-packages.md` (`9d6b4c2`) separates
obliques from keyed reductions. [obliques.mojj](obliques.mojj) derives nine words
using [integer-keys](../integer-keys/README.md)' dense membership-mask/dot idea.
Only this trial directory changes.

For a rank-two Int64 matrix `M`, group `d` contains cells with `row + column = d`.
`rowSites plus insert columnSites` generates these labels. `ids` generates
`0..rows+columns-2`, and `groups dot ravel` sums each group's selected atoms.
`present` makes the group count zero when either axis is empty, including `0×0`.
Outputs are rank-one Int64, ordered by increasing **group label**.

Polynomial coefficients are signed integers in ascending powers. Their outer
product's anti-diagonals collect equal powers:

```mojj
import obliques
a is 2 _3 1
b is _1 4 2 _1
products is a times insert b
obliques.sums products
a obliques.convolve b
```

Both results are `[-2, 11, -9, -4, 5, -1]`.
For nonempty vectors of lengths `m,n`, the output length is `m+n-1`;
trailing zero coefficients are retained. Either empty vector gives an empty
Int64 result, matching pinned J.

## Run

From the repository root, with its pinned toolchain and J already installed:

```sh
pixi run python -B tests/trials/integer-obliques/check.py --output tests/trials/integer-obliques/results.json
pixi run mojj run tests/trials/integer-obliques/example.mojj
```

The recorded run reused an installed toolchain and cached J without downloading
or creating an environment. For an isolated checkout, replace these paths:

```sh
toolchain=/path/to/existing/mojj/.pixi/envs/default
j64=/path/to/existing/mojj/build/reference/runtime/j64
MODULAR_HOME="$toolchain/share/max" PATH="$toolchain/bin:$PATH" \
  "$toolchain/bin/python" -B tests/trials/integer-obliques/check.py \
  --jconsole "$j64/jconsole" --output tests/trials/integer-obliques/results.json
```

[check.py](check.py) reuses [the pinned J harness](../../reference/README.md):
executable/library SHA-256 checks, version check and script completion marker.
It expands the authored words with the CLI's expander and compiles actual
`Expr` calls against **this checkout's** `src` (`--fp-mode contract=off`).
The compiled session checks all seven example results with their dtypes and shapes.
The separate CLI run imported `obliques.mojj` and printed the same matrix,
three nonempty vectors, and three empty vectors in order.
Temporary builds and scripts are removed on exit. Omit `--output` for a checks-only run.

## Recorded results

[results.json](results.json), recorded 2026-12-11 on Darwin arm64 at source
revision `8561bec`, retains revisions, source/harness checksums, inputs and typed
outputs (identical three-way rows stored once). Mojo `1.1.0 (8189361e)`,
Python `3.15.2`, and pinned J `9.6.3` passed:

| Coverage | Count | Checks |
| --- | ---: | --- |
| Matrices | 142 | Labels, group IDs, full Boolean masks, sums: 568 typed results |
| Polynomial pairs | 209 | Outer product, staged sums, composed convolution: 627 typed results |
| Example displays | 7 | Actual noun sentences, including empty results |
| J-only order probes | 4 | Base-100 order encoding and subtraction on `3×4` and `4×3` matrices |

All **1,195** shared results agree exactly in values, dtype, rank and shape with
J and independent Python integers: a nested matrix loop, and direct polynomial
accumulation of `a[i]*b[j]` into `i+j` without a matrix. Missing, extra and
duplicate result IDs fail.

Fixtures cover every matrix shape and polynomial length pair from zero through
six; distinct positional magnitudes, both rectangle orientations, singleton
axes, all-zero and binary-valued Int64 inputs, signs and cancellation; all 81
`2×2` matrices over `[-1,0,2]`; and all 144 pairs of length-one/two vectors
over that alphabet. Named cases include unequal lengths 9 and 6, identity,
trailing zeros, exact values beyond `2^53`, both Int64 endpoints,
and products `3037000499²` and `(-2^62)*2`. Pinned J explicitly returns dtype
code `4` (integer), rank one, shape `[0]` on either empty matrix axis.
Every product and running sum fits Int64. Per-diagonal positive and negative
totals are also bounded, so every summation order is safe for these fixtures.

## Scope and cost

This verifies **integer sums**, not generic ordered oblique semantics. J-only
probes observe increasing row order and right-fold subtraction on the tested
rectangles: the example `3×4` matrix's base-100 encodings are
`[11,1221,132231,142332,2433,34]` and `-//.` returns
`[11,-9,22,23,-9,34]`. These distinguish traversal and association; integer
sums alone cannot. No generic `u/.`, boxing, ragged groups or fold-order
compatibility is claimed.

For `A=rows*columns` atoms and `D=rows+columns-1` nonempty groups, the phrase
materializes `A` labels and a **`D×A` Boolean mask**, then performs a dense dot:
`O(D*A)` work and storage, plus the caller's `A` outer products. Empty axes
give `D=0`. The largest tested outer product has 54 atoms and the largest
mask 756 cells. The retained run took 0.010s in J, 16.811s compiling Mojo and
0.166s executing Mojj's batch. These are single-run costs without cache control,
not benchmarks or evidence of automatic optimization.

No Float64, overflow/promotion policy, arbitrary ranks, malformed inputs,
allocation limits, generic oblique operations, large-scale performance or
cross-platform behavior was tested. Interactive terminal input was outside this
file-based CLI check. Core suites
(`pixi run test`, `demo`, `package-smoke`) were skipped because this changes
only an isolated trial and reuses an installed toolchain.
