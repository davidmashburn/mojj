# Rank-two diagonal by gather

This addresses the diagonal stub using the shipped
[Mojj contract](../../../docs/SYNTAX.md#dense-linear-algebra): a rank-two
matrix produces a vector of its main diagonal, retaining its dtype and
`min(rows, columns)` atoms. No equivalence to a J primitive or higher-rank
diagonal is claimed.

The [authored phrase](diagonal-gather.mojj) is:

```text
sites is iota of (minimum insert) of shape
diagonalIndices is sites plus sites times (tail of shape)
diagonalGather is diagonalIndices gather ravel
```

Read it as: enumerate the shorter axis; each site is both a row and a column;
gather those addresses from the flattened matrix. Row-major address `(i,i)`
is `i + i * columns`. Gathering a vector of addresses already gives a vector,
so no output reshape is needed. This spelling also removes the literal `1`
from the tempting `sites times (1 plus width)` spelling. That alternative
raises integer overflow on a valid empty shape `0 × Int.MAX`, before the
empty multiplication. The selected phrase never forms `width + 1`.

Under the [counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md), this is
a **nine-leaf upper bound for the rank-two fragment**: monadic `shape`, `iota`,
`tail`, `ravel`; dyadic `minimum`, `plus`, `times`, `gather`; and modifier
`insert`. Repeated words bill once; alias binding, composition, grouping and
trains are free wiring. There are two helper aliases and one result alias,
no candidate literals, and no host-supplied index map. Fixtures and reference
calls are outside the count. This is not a minimality claim.

## Focused evidence

From the repository root, with pinned Mojo 1.1.0 and imports from `src`:

```sh
python3 tests/trials/primitive-basis/diagonal-gather.py
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/diagonal-gather.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/diagonal-gather.mojo
```

All three commands passed on 2026-12-11.

The [parity check](diagonal-gather.py) uses the CLI's actual `expand_verbs` to
assert that the authored alias expands to the compiled `DIAGONAL` string in
the [typed replay](diagonal-gather.mojo), and audits its nine-word leaf set.
The CLI compares nine source blocks, eighteen displayed results, against
`diagonal`: both rectangle orientations, a square, both singleton-axis
orientations, a singleton matrix, and both empty-axis orientations plus `0 × 0`.

The typed replay checks **117 rank-two nouns against two expectations each
(234 comparisons)**: all 36 shapes with extents 0–5, one `8 × 8` fixture,
and `0 × Int.MAX` / `Int.MAX × 0`, each in Bool, Int64 and Float64. One
reference is the real `mojj.diagonal`; the other is built while visiting
rows and columns, retaining atoms when the coordinates are equal, without
using the candidate's address formula. Assertions cover dtype, dimensions,
length and exact atoms; Float64 is compared as UInt64 bits. The `8 × 8`
diagonal contains every chosen pattern: integer extrema and values beyond
Float64's exact-integer range, both zeros, both infinities, signed quiet-NaN
payloads, a signaling-NaN payload and a finite value one bit above `1.0`.

Six additional invalid-rank probes establish the domain limit. Native
`diagonal` rejects all six. The phrase accepts an empty vector, a singleton
vector, a `2 × 2 × 2` noun and a `2 × 0 × 3` noun; it rejects a scalar and a
length-three vector. Shared rejection does not establish matching diagnostics.
One further probe asserts the `width + 1` alternative's overflow on
`0 × Int.MAX`; all six extreme-empty dtype/orientation cases succeed with
the selected phrase and the native word, without large allocations.

The evidence applies to valid dense owned rank-two nouns at base
`b7eab978c731346adfa96c6f919ef9147da50955` plus these trial files. It does not
exhaust atom values, malformed storage, allocation limits or all representable
shapes. For valid nonempty matrices whose atom count fits Int, the mathematical
addresses lie within `[0, rows * columns)`, but resource behavior is unmeasured.
The [derivation backlog](derivation-backlog.md) records this rank-two result.
Verification covered the focused native, CLI and alias checks. Full test, demo
and package suites were skipped for this trial.
