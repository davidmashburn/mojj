# Integer greatest common divisor

The J1 trial uses dyadic J `+.` to reduce sample-rate conversion ratios.
For 44,100 Hz to 48,000 Hz, the common divisor is 300. Upsampling by 160
and downsampling by 147 gives the exact ratio. The reverse conversion needs
147 and 160. The checker also covers integer decimation and equal rates.

Run `pixi run mojj run tests/trials/integer-gcd/rates.mojj` for the
two-rate caller. It imports this [two-line module](euclid.mojj):

```text
step is tail append (tail residue head)
common is abs of sum of (step repeat 96)
```

For an Int64 pair `a b`, one step returns `b` followed by the remainder
of `a` divided by `b`. A zero divisor returns the dividend, so once one
entry is zero, each further step swaps the entries. Their sum preserves
the surviving signed divisor. Taking the magnitude **last** avoids promoting
an input of Int64.min before its common factors have been found.

The fixed count is specific to Int64. After one nonzero remainder the operands
have the same sign and decrease in magnitude. Reading Euclid's divisions
backwards, each previous magnitude is at least the sum of the next two.
Consecutive Fibonacci numbers give the slowest decrease, and the 93rd
Fibonacci number exceeds 2^63 (counting F1 = F2 = 1). Thus 96 steps also
allow for initial ordering and signs. For example, the ascending pair F91,
F92 still leaves `2 1` after 90 steps. All inputs pay for 96 iterations,
including equal rates. This trial makes no performance claim.

After installing the [reference runtime](../../reference/README.md), run
`pixi run python tests/trials/integer-gcd/check.py`. It verifies the J binary,
libraries and version. Across 841 distinct signed pairs, the phrase and
dyadic J `+.` matched Python's arbitrary-precision `math.gcd`, including
result rank, shape and dtype. Cases cover all 121 pairs from eleven boundary
values, the four rate conversions, and consecutive Fibonacci pairs through
F92 in both orders with every sign combination. The separate J checks retain
the four rational conversion ratios, Boolean OR, vector promotion, length
error and character-domain error.

## Proposed Mojj domain

For an explicit integer gcd, start with two Int64 operands, scalar
extension and agreement on aligned vector shapes. Return nonnegative Int64
values, with zero for two integer zeros. Raise if a result exceeds Int64.
The endpoint cases are important even for exact inputs. In pinned J,
`Int64.min +. 2` gives integer 2. Pairing the minimum with zero or itself
requires positive 2^63, so J promotes the result to Float64. In a single
vector, promotion can round adjacent answers together. The checker
observes the same Float64 value for gcd(min, 0) and gcd(max, 0) when
they are evaluated together. An exact-integer Mojj contract would reject
that vector.

Mojj's existing [or kernel](../../../src/mojj/predicates.mojo) accepts
Boolean-valued integer and floating-point atoms and returns Boolean storage.
Changing dispatch on Int64 alone would change the dtype of existing calls
such as OR on two integer zeros. This reference trial leaves the spelling
decision open. The trial phrase takes one two-atom Int64 vector and returns a scalar.
For the unrepresentable positive magnitude it returns Float64 2^63, as J
does for the scalar cases. An explicit checked integer kernel with the
proposed rejection policy, mixed-dtype agreement, higher-rank cells and
LCM remain open.
