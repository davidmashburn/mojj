# Which derivative did the author ask for?

Keep a separate edge from each derivative wrapper to its operand. The
calculation reachable from the root can answer a different question
from the one an inspector asks. In this trial, `increment derivative` and
`decrement derivative` both gave **the same reachable records**, including
node IDs, child slots, roles, positions and the value 1. Their operands
remain in the arena, disconnected. An inverse of the expanded formula
cannot decide between them.

## Three different functions

Here `D[t -> body](a)` means differentiate the displayed function with
respect to its local variable, then evaluate the derivative at `a`.
This is display notation. It adds no binding or Mojj syntax. The last
column is an independent native evaluation at x = 0.5, rounded here.

| Written phrase | Preserve the operation | Follow the generated calculation | Value |
| --- | --- | --- | ---: |
| `(square of sin) derivative` | `D[t -> sin(t)^2](x)` | `(2 * sin(x)) * cos(x)` | 0.84147 |
| `square derivative of sin` | `D[t -> t^2](sin(x))` | `2 * sin(x)` | 0.95885 |
| `square of sin derivative` | `D[t -> sin(t)](x)^2` | `cos(x)^2` | 0.77015 |

The second row is particularly easy to mislabel. Writing
`d/dx (sin(x)^2)` there would multiply by an extra cosine. Numbering
local variables by depth also handles `square derivative derivative`
as `D[t1 -> D[t2 -> t2^2](t1)](x)`. Its expanded result is 2.

## What information is enough?

1. **Record wrapper ID → operand ID when tracing.** The probe instruments
   [derivative](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/src/mojj/_syntax.mojo#L937-L945)
   in a temporary copy, after substitution. Keep the existing child for
   evaluation. A single source offset cannot key this table. In the
   example below, both wrappers point at byte 22 in the definition.
   The observed edges are 11 → 1 and 8 → 5. Neither use contributes a
   top-level derivative token.

   ```text
   modifier slope u is u derivative
   (square slope) minus (sin slope)
   D[t -> t^2](x) - D[t -> sin(t)](x)
   ```

2. **Keep source with the semantic view.** For a directly written adverb,
   the existing trace sufficed in nine cases. Select the shortest
   derived-verb span ending at the token's end, trim the adverb and
   reparse the operand. Its structure matched the captured operand each
   time. In `square of sin derivative`, two groups end at byte 24.
   Choosing the larger group would differentiate the composition.
   Reparsing is a diagnostic experiment. Saving the operand extent
   at reduction avoids a second parse. Preserve the modifier use site
   separately for highlighting. Even with the extra edge, `sin derivative`
   and `(1 bind circle) derivative` produce the same normalized notation.
   An already expanded saved definition needs an explicit expanded label
   if its original source is unavailable.

3. **Make structure and cost visible.** Pass the same input to both
   sides of a fork. The two subtraction trees give `x - (x^2 - 2*x)`
   and `(x - x^2) - 2*x`. Keep assembly as named calls, for example
   `laminate(append(x, x^2), stitch(sin(x), 2*x))`. Native checks on
   `[2,3,4]` give three different shapes for the simpler forks below.
   A uniform pair of brackets would hide this distinction.

   | Fork | Shape | Flat output |
   | --- | --- | --- |
   | `identity append square` | [6] | 2 3 4 4 9 16 |
   | `identity stitch square` | [3,2] | 2 4 3 9 4 16 |
   | `identity laminate square` | [2,3] | 2 3 4 4 9 16 |

   Bound **both visits and emitted bytes**. Applying `u plus u` twelve
   times to square used 25 syntax nodes and exceeded 256 visits. Composing
   ten copies of `identity plus identity` used 49 nodes, stayed within
   that visit budget and printed 1,024 occurrences of x in 6,139 ASCII
   bytes. The trial rejects oversized fragments after constructing them.
   A streaming writer should check before allocating the next fragment.

## Replay

From the research worktree, with the two local Git repositories and the
existing Mojj Pixi environment (Mojo 1.1.0), run without Python optimization.

```sh
python3 research/notation/trial.py ../mojj ../moxi
```

[The driver](trial.py) archives Mojj `48e4c5bee74653c93ee7fb8b40507f317782d127`
and reads the Moxi model at `f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f`,
matching the [first display experiment](../symbolic/README.md). It builds
[the probe](probe.mojo) in a temporary directory and compares traced and
plain parser records. Expected totals are 18 pairs, 9 direct operand
reparses and 24 distinct generated documents that Moxi parses without
error nodes and serializes byte for byte. The pinned compiler warned
about unreachable code in `strings.mojo` lines 880 and 883.

The Python renderer handles these fixtures only. The native checks cover
the three derivatives and three simple array forks, not the nested
assembly's runtime shape. No session rebinding, CLI integration, visual
layout, editing, symbolic simplification or production changes were tested.
