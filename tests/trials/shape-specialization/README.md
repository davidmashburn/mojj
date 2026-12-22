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
compiled phrase. This trial does not unroll the reduction or choose an
implementation based on timing.

On macOS arm64, build `8189361e`, the default and `--fp-mode contract=off`
runs each passed eleven cases against `Expr["mean of square"]`. The two
orders of three ones and 2²⁷ distinguish the traversal. For
`[134217729., 1.25]`, separate rounding gives 9,007,199,388,958,720.
Contracting the first square with the addition would give two more.
The tests compare nonempty results bitwise and require NaN on empty input.
They also check a mismatched runtime length and require the rank-two
fixture to fail compilation with the vector diagnostic.

The generic path has no explicit rounding fence. Agreement on these inputs
and this compiler does not establish contraction behavior on other targets.
No derivative rule, parallel reduction or general type inference follows
from this one specialization.
