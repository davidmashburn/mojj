# Specializing one square mean

Run `pixi run --locked python3 tests/trials/shape-specialization/run.py`
from the repository root. The trial uses Mojo 1.1.0 and the existing
`Map[Square]` and `Mean` types. No production dispatch changes.

[SquareMean](fixed.mojo) carries the Float64 element type and vector rank
through the map, then drops the only axis for the mean. An optional static
extent supplies the reverse loop bound. A mismatched length raises before
indexing. With a dynamic extent or a known empty vector the implementation
uses the original generic mean. For a positive fixed extent it keeps the
original right fold and fences each product before addition, like the
compiled phrase. The static implementation uses a loop. The streaming control below
also checks callers that unroll it.

On macOS arm64, build `8189361e`, the default and `--fp-mode contract=off`
runs each passed eleven cases against `Expr["mean of square"]`. The two
orders of three ones and 2²⁷ distinguish the traversal. For
`[134217729., 1.25]`, separate rounding gives 9,007,199,388,958,720.
Contracting the first square with the addition would give two more.
The tests compare nonempty results bitwise and require NaN on empty input.
They also check a mismatched runtime length and require the rank-two
fixture to fail compilation with the vector diagnostic.

## Extending the check

The next sweep takes every ordered pair and triple from eleven values,
including both signs, subnormals and values whose squares overflow.
Before the fix, on macOS arm64 at `8df14eb`, the generic and dynamic
paths each disagreed with the compiled phrase on the same four pairs
and 53 triples in default mode. The fixed path agreed throughout. With
contraction disabled all three agreed.

For example, the right fold on `[-0., 134217727., -1.]` starts at 1.
The exact middle square is 18,014,398,241,046,529. It rounds down by
one, then adding 1 rounds back to 18,014,398,241,046,528. Contracting
that square and addition instead gives 18,014,398,241,046,530.

The generic `Sum` now rounds each completed source read before adding
it. This also applies to `Mean`. It does not force a rounding boundary
inside a custom operation. The eleven original cases and 1,452 new
vectors passed in both modes on macOS arm64. The runner also checks
two runtime extent errors and requires specific compiler diagnostics
for invalid rank, element type and extent.

The same vectors exercise `MeanFold[Square]` with an unrolled caller for
lengths through five, and `SharedReduce` with a shared square transform.
Before rounding each fold item, the unrolled `SumFold[Square]` at
`6a6fccc` returned 18,014,398,241,046,530 in default mode on the M4 for
`[-0., -1., 134217727.]`. The runtime loop returned 18,014,398,241,046,528.
The streaming and shared means now match the compiled phrase in both modes
over the same input set.

These checks establish neither a speedup nor a general shape inference
rule. No derivative or parallel reduction is involved.
