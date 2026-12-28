# Typed bit packing

[packing.mojo](packing.mojo) compares two point-free phrases with the actual
public `jj.packbits` and `jj.unpackbits` APIs. Their callers supply the same
typed vectors as those APIs. The adapters widen UInt8 atoms to Int for Mojj's
numeric noun storage and narrow checked Int results back to UInt8; they do
not build indices, select a phrase, or perform bit arithmetic.

```text
byteCount is plus insert of (0 bind equal) of (8 bind residue) of iota of tally
rows is ((append bind 8) of byteCount) reshape ((append bind 0 0 0 0 0 0 0) of (0 bind unequal))
pack is ((plus insert of (times bind 128 64 32 16 8 4 2 1)) rank 1) of rows
unpack is ravel of (2 bind residue) of floor of ((divide table) bind 128 64 32 16 8 4 2 1)
```

To pack a vector, count byte starts, normalize nonzero values, append enough
zeros, group eight bits, and sum each row with the MSB-first weights. The
seven appended zeros are sufficient for every final partial byte. Reshape
discards the unused suffix. Counting positions divisible by eight avoids
floating-point length conversion and tolerant rounding. An empty input
produces a `[0,8]` row array and an empty packed vector.

Unpacking divides each byte by each weight, takes the floor, and keeps the
residue modulo two. Ravel preserves byte order and MSB order within each
byte. UInt8 values and these binary fractions are exactly representable in
Float64, and their nonintegral quotients are far from the rounding tolerance.
The numeric result is an Int vector, including for an empty byte input.

The domain is the public typed signatures: `List[Int]` to `List[UInt8]` for
packing, and `List[UInt8]` to `List[UInt8]` for unpacking. Every nonzero Int,
including `Int.MIN` and values beyond Float64's exact integer range, means
one. Unpacking retains all eight bits of every byte, including pack padding.
Equivalence concerns successful evaluations with representable intermediate
shapes and available storage. These materialized phrases need more temporary
storage than the native loops; allocation behavior, arbitrary noun inputs,
and substitution under modifiers are outside the claim. No performance
comparison was run.

The replay includes 2,047 normalized patterns through ten bits, eight
singleton Int boundary cases, nine longer lengths around byte boundaries,
and an explicit bit-order witness: 2,065 packing cases in total. Each
compares against native packing and checks normalization and padding after
derived unpacking. It also compares
259 byte vectors against native unpacking: empty, every singleton byte, all
256 values in order, and a mixed multi-byte vector. Native repacking checks
those byte vectors independently. Both paths check that caller inputs retain
their values. The explicit `177,128` witness checks bit order and padding.

`binary_repr` remains open. Its public contract includes signed, unpadded
text for every machine Int, including `Int.MIN`. The numeric byte phrases do
not establish that contract or a full-domain signed magnitude conversion;
this is a scope boundary, not an inexpressibility claim.

Run the native comparison from the repository root.

```sh
pixi run mojo run -I src tests/trials/primitive-basis/packing.mojo
```
