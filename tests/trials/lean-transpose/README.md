# Rank-two transpose checks with Lean

This trial implements the second candidate in
`origin/project-planning:plans/lean-rewrite-checks.md`. All files live here;
the polynomial proof trial and the library are unchanged.

From the repository root:

```sh
pixi run python3 tests/trials/lean-transpose/check_transpose.py --record
```

The checker uses the **already installed** `leanprover/lean4:v4.36.0` through
`elan run` without `--install`. There is no Lake/mathlib dependency, download,
or change to the project's Mojo pin. For just the proof, run
`lean Transpose.lean` from this directory. For just the native checks:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/lean-transpose/native_checks.mojo
```

## Proved claims

[Transpose.lean](Transpose.lean) uses exact, unbounded natural numbers. With
source shape `[h, w]`, it models the reversed shape, its product, the flat
output sites, quotient/remainder coordinates, and a gather from an arbitrary
source-atom lookup. The fifteen named theorems establish:

- Reversing the shape gives `[w, h]`, with trailing width `h`, and preserves
  the atom count `h * w`.
- The gathered list has exactly the output shape's atom count. When `h = 0`
  or `w = 0`, both the exact swapped shape and the empty site/value lists are
  proved directly. This includes `[0, 0]`; these shape claims do not rely on
  vacuous quantification over elements.
- A valid flat output index `k < w * h` implies positive extents. Its row
  `k / h` is below `w`, its column `k % h` is below `h`, and reconstructing
  the output flat index returns `k`.
- For `r < w` and `c < h`, splitting `r * h + c` returns `(r, c)`, and the
  gather expression selects source coordinate `(c, r)` at offset
  `c * w + r < h * w`. The flat form is `(k % h) * w + k / h`.
- If the source atom count fits a supplied machine bound, the source offset
  and its multiplication intermediate fit too. This concerns integers,
  not allocation feasibility or storage bytes.
- `runtime_offset_if_exact` makes the runtime premise explicit: **if** the
  actual row equals `k / h` and column equals `k % h`, the actual arithmetic
  selects the proved, in-bounds offset.

Every theorem has a checked `#print axioms` report. This run used only
`propext`; the checker allows Lean's standard `propext`, `Quot.sound`, and
`Classical.choice` and rejects other axioms, incomplete proofs, missing/duplicate
reports, and diagnostics. It does not accept a compilation exit code alone.

## Connection to the actual phrase

[check_transpose.py](check_transpose.py) reads the real
[transpose.mojj](../primitive-basis/transpose.mojj), checking **each** of its
three source blocks against a deliberately narrow, reviewed mapping:

| Authored stage | Exact Lean interpretation / runtime boundary |
| --- | --- |
| `reverse of shape` | `outShape = reverse [h, w]` |
| `tail outShape` | `outWidth = h` |
| `iota times insert outShape` | `sites = range (shapeSize outShape)` |
| `floor sites divide outWidth` | `outRow = k / h`, **conditional** on Float64 divide/tolerant floor matching exact division |
| `outWidth residue sites` | `outCol = k % h`; divisor is on the left |
| `tail shape source` | Source row width `w` |
| `outCol times srcWidth`, then `colPart plus outRow` | `sourceFlat = (k % h) * w + k / h` |
| `sourceFlat gather ravel source`, then `outShape reshape ...` | Gathered values and independently retained shape |

The checker compiles the original file's sentences into calls to the real
`mojj._session.assign_phrase` / `evaluate`, using the CLI's actual `expand_verbs`
for the one verb alias. It checks all seven displays against independently
specified shapes and values. It also
copies the **validated file's actual stages** into a temporary instrumented
phrase. That runs through the real parser/evaluator for every pair of extents
0–4: 25 layouts and 225 displays. Rows, columns, offsets, derived values and
shapes, `|:`, and `numpy.transpose` are checked against a nested-coordinate
oracle that does not use division/remainder. Checking intermediate displays
helps distinguish a parser/operand-order error from a final-value coincidence.
The generated Mojo session drivers are retained for inspection. An initial
`bin/mojj run` check did not complete and was terminated while its Mojo
debugger/REPL was still running; the cause was not diagnosed. The compiled
drivers exercise the parser/evaluator directly.
CLI/REPL transport is **unverified**, and the driver is deliberately limited
to this phrase's bindings, alias, and display sentences.

Four source mutations must fail correspondence checking: reversed residue
operands, wrong source width, wrong quotient divisor, and missing shape reversal.
Two deliberately false Lean equations must fail in `decide`: a wrong stride
at a concrete nonsquare site and an unswapped empty shape. Missing and
unfinished axiom reports supply two more rejection controls: **eight total**.
These checks are a tested correspondence boundary, not a formal proof of the
Mojj parser, primitive implementations, reshape, or gather storage operations.

## Native shape and arithmetic boundaries

[native_checks.mojo](native_checks.mojo) retains the phrase's actual primitive
sequence, including Float64 divide followed by tolerant floor; it does not
substitute integer `//`. It checks:

- Every shape with extents 0–8 for Int64, Float64, and Bool: **243 typed cases**,
  including empty and nonsquare arrays. Derived, `|:`, and `numpy_transpose`
  shapes, dtypes, atom counts, and values match a coordinate-loop oracle.
  On the nonempty sites, the real row/column primitives also match exact Int
  quotient/remainder. Floating fixtures are finite exact quarter-integers.
- Shape atom counts at `Int.MAX`, overflow rejection beyond it, and negative
  axes rejected even in the presence of a zero axis. Byte-count limits are
  checked separately without allocating large storage.
- Both placements of a zero axis with nonzero extents `0`, `1`, `2`,
  `Int.MAX // 8`, and `Int.MAX`. Core transpose and the derived primitive
  sequence preserve the swapped shape without touching nonexistent atoms.
  `numpy_transpose` accepts the byte-representable cases and rejects
  `[Int.MAX, 0]` / `[0, Int.MAX]`: its validation bounds the product of
  **nonzero** extents times the item size, even for empty arrays. General
  `shape_size`, in contrast, returns zero for those valid empty shapes.

**Representability does not establish the integer-floor premise.** The native
checks deliberately verify two counterexamples using scalar operations, with
no giant source allocation:

| `h`, `w`, `k` | Exact row | Actual row | Consequence |
| --- | --- | --- | --- |
| `2^45`, `1`, `2^45 - 1` | `0` | `1` | Tolerant floor rounds up; source offset is `h * w`, one past the end |
| `1`, `2^53 + 2`, `2^53 + 1` | `2^53 + 1` | `2^53` | Float64 conversion loses an integer; source offset is wrong |

Both source shape products and their Int64 byte counts pass native validation.
The first example's operands **and quotient** are exactly representable in
Float64; tolerant floor alone breaks the law. Even restricting integers below
`2^53` or assuming division itself is exact would not justify ordinary floor.
The examples establish a failure of the phrase's index arithmetic; they do not
establish that allocating/evaluating those enormous full arrays is feasible.

## Evidence and uncovered cases

With `--record`, successful runs retain [results.json](checked/results.json),
[axiom reports](checked/lean-check.txt), [original output](checked/actual-trial.txt),
the [original session driver](checked/actual-driver.mojo),
the [instrumented phrase](checked/instrumented.mojj) and its
[session driver](checked/instrumented-driver.mojo) and
[output](checked/instrumented-output.txt), plus [native output](checked/native-check.txt).
The report includes the Git base, toolchain versions, and hashes of the phrase,
proof/checker/native tests, CLI sources, all library Mojo sources, and Pixi
configuration. Recording fails if those inputs change during the run. Scratch
phrases and failed proof controls are removed automatically.
The [checker output](checked/checker-output.txt) comes from a clean checkout of
`0c83e3c` with the trial added. All 93 recorded source hashes were verified.

The universal Lean result is about the exact Nat model. It does **not** prove
the real phrase correct for all representable arrays; the counterexamples
disprove that unrestricted arithmetic correspondence. No sufficient general
Float64/tolerance size bound is proved. Machine conversion, allocation/OOM,
byte-addressing, parser correctness, error equivalence, aliasing/ownership,
NaN payloads/signed-zero preservation, higher ranks, arbitrary axis
permutations, malformed nouns, and performance are outside the proof.

Native execution is finite evidence, not a proof over every machine input.
No core code changed, so the full `pixi run test`, `pixi run demo`, and
`pixi run package-smoke` suites and unrelated primitive-basis trials were
skipped for this trial.

### Transpose with integer indices

The [integer-table phrase](../primitive-basis/swapaxes-rank2.mojj) builds an
index matrix directly. For a source with height `h` and width `w`, its row
starts are `0, w, …, (h−1)w`. Each source column `c` adds its index to these
starts, so the entry at output coordinate `(c,r)` is `r*w+c`. This is the
source offset in `coordinate_transpose`. For an occupied cell, the row start
and final offset both lie between zero and `h*w−1`. They therefore fit Int64
whenever the positive atom count fits. The phrase uses checked integer
multiplication and addition throughout the index calculation.

Run the [table checker](check_table_indices.py) with
`pixi run --frozen python3 tests/trials/lean-transpose/check_table_indices.py`.
It loads the actual verb definitions into the CLI and checks both the index
matrix and gathered data on rectangular, singleton and empty inputs. At the
two large coordinates from the counterexamples above, plus one near the Int64
limit, it exercises the row-start multiplication and table addition on
one-element vectors. All seven layouts and all three arithmetic probes passed
on Mojo 1.1.0 using the library sources at `29b8d94`. The large probes
exercise only the arithmetic.

The phrase materializes both axis vectors as well as the index matrix. Even
a zero-height input with a large width requires a column vector of that
width. The Lean bound concerns integer offsets. Allocation feasibility and
the runtime implementation of table and gather remain outside that proof.
