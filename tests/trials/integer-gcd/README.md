# Integer greatest common divisor

The J1 trial uses dyadic J `+.` to reduce sample-rate conversion ratios.
For 44,100 Hz to 48,000 Hz, the common divisor is 300. Upsampling by 160
and downsampling by 147 gives the exact ratio. The reverse conversion needs
147 and 160. The checker also covers integer decimation and equal rates.

Run `pixi run python tests/trials/integer-gcd/check.py` after installing the
[reference runtime](../../reference/README.md). It verifies the pinned J
binary, libraries and version. It compares all 121 ordered pairs drawn from
eleven signed Int64 values against Python's arbitrary-precision
`math.gcd`, and compares the four ratios against `fractions.Fraction`.
J reports a length error for conflicting vector lengths and a domain error
for a character argument. The four Boolean pairs give the usual OR table.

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
decision open. It exercises the J side of the proposed contract. A Mojj
integer kernel, mixed-dtype agreement, higher-rank cells and LCM remain open.
