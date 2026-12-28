# Logarithms on exact power grids

[log-grid.mojj](log-grid.mojj) counts power thresholds to construct
`numpy.log2` on all finite Float64 powers of two, from `2^-1074` through
`2^1023`, and `numpy.log10` on the exactly representable integer-valued
powers of ten, `10^0` through `10^22`.

```text
binaryAtMost is (2.0 power ((iota 2098) minus 1074.0)) bind less_equal
decimalAtMost is (10.0 power iota 23) bind less_equal
log2Grid is ((plus insert of binaryAtMost) minus 1075.0:) rank 0
log10Grid is ((plus insert of decimalAtMost) minus 1.0:) rank 0
```

Read each logarithm as “count the powers at or below this atom, then
subtract the grid's origin.” The comparisons use Mojj's relative
tolerance, discussed below. The binary grid has 2,098 thresholds. At
`2^k`, exactly `k + 1075` pass, so subtraction gives `k`. The decimal
grid has 23 thresholds; at `10^k`, exactly `k + 1` pass. The floating
offsets make the answers Float64, including positive zero at one.
`rank 0` applies this scalar calculation at each atom and preserves the
input shape, including empty frames.

The bound noun sentences generate the grids with `power` and `iota`.
Their values are powers, rather than a table of logarithm answers. The
binary exponents are `-1074` through `1023`, covering the 52 subnormal
powers before the smallest normal power, `2^-1022`.

Every integer-valued decimal power is exact through `10^22`. After removing its power
of two, `10^k` needs the odd significand `5^k`; `5^22` fits in 53 bits
and `5^23` does not. Negative decimal exponents have a factor of five
in the denominator and have no exact finite binary representation.

The full-grid checks compare both constructions and native words with
independent exponent sequences. They subtract first and compare the
residual to zero so relative tolerance cannot hide a nonzero error.
Each check displays one Boolean. The full sweep treats both zero signs
as equal. Separate literal fixtures check zero signs in exact mode.
Literal expected values separately cover the smallest subnormal, the
largest binary power, one, the largest decimal power, a subnormal vector,
a matrix, a rank-three array and two empty shapes. Native Mojj logarithms
lift the C `log2` and `log10` kernels from
[numpy_unary.mojo](../../../src/mojj/numpy_unary.mojo) through
[_Libm](../../../src/mojj/scientific.mojo); the trial checks their values
on these grids rather than assuming a generic logarithm is exact there.

Outside the stated grids, the construction is a step function. It does
not interpolate or check membership. Mojj's `less_equal` uses relative
tolerance `2^-44`, so it counts an immediately preceding Float64 value
as equal at these normal thresholds. Adjacent-value probes around one,
ten and both upper endpoints assert this behavior. For example, the
predecessor of `2^1023` gives `1023`, and the successor of `10^22` still
gives `22`. The powers within each grid are far enough apart that this
tolerance never merges two thresholds. Both nearest Float64 neighbors of one
disagree with the native logarithms. Three times the smallest subnormal
also distinguishes the binary count from the fractional logarithm.
At zero, negative values and NaN, all comparisons fail and the outputs
are `-1075` and `-1`; positive infinity saturates at `1023` and `22`.
Separate assertions check these counterexamples. The rounded Float64
literal `1.0e23` is outside the exact decimal grid: its count remains
`22`, while the native logarithm gives `23`.

These are counting constructions on explicit finite domains. They retain
comparison, reduction, rank and grid-generation words as leaves and make
no general primitive-basis elimination or performance claim.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/log-grid.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/log-grid.mojj
```
