# Two scaled Bessel words from one Clenshaw fold

[clenshaw.mojo](clenshaw.mojo) shares one ordinary `jj.Expr` recurrence
between `scipy.special.i0e` and a restricted exact domain of
`scipy.special.i1e`. This is a staged typed trial. The adapter validates a
Float64 scalar and dispatches the interval, zero, and sign cases; it imports
the existing coefficient tables. It performs no numerical host loop.

```text
records is ((append bind 0.0) rank 1) of (append rank 0)
product is (head of left) times (head of right)
next is ((product minus ((1 bind gather) of right)) plus ((1 bind gather) of left))
step is next append ((0 1 bind gather) of right)
fold is (step insert) of (append bind 0.0 0.0 0.0) of reverse
finish is (0.5 bind times) of (head minus tail)
lowerCoordinate is (minus bind 2.0) of (divide bind 2.0)
upperCoordinate is (minus bind 2.0) of (32.0 bind divide)
```

Read the fold as “take the coordinate times the newest state, subtract the
previous state, add the next coefficient, and shift the two saved states.”
`records` pairs one scalar coordinate with every coefficient, then appends
one padding atom. Its rows are `[t, c, 0]`. The accumulator instead means
`[b0, b1, b2]`; `step` returns `[t*b0 - b1 + c, b0, b1]`, with the displayed
arithmetic grouping. The unused record padding keeps every row width three.

The native tables already store coefficients in evaluation order. `insert`
folds from the right, so `fold` reverses the rows and appends one zero seed.
It visits the original first coefficient first. That extra initial step
produces `[c0, 0, 0]` exactly because all four first coefficients are finite
and nonzero. Every later step matches the native state update. `finish`
returns `0.5 * (b0 - b2)`.

The host selects the lower interval when `abs(x) <= 8`. Its coordinate is
`abs(x)/2 - 2`. The upper coordinate is `32/abs(x) - 2`; both upper results
are divided by `sqrt(abs(x))`. Lower I1e additionally multiplies by
`abs(x)`. A negative nonzero I1e input then negates the result. Explicit
zero dispatch returns one for I0e and positive zero for either sign of
I1e's input zero, matching the public words.

## Exact domains and FMA boundary

Use `--fp-mode contract=off`, the same build and Float64 environment for
both sides, round-to-nearest arithmetic, successful allocation, and
well-formed owned scalar nouns. I0e admits every finite Float64 scalar.
Its [native recurrence](../../../src/mojj/_i0e.mojo) uses the same separate
multiply, subtract, and add, in the same order. The square-root stage uses
the platform's Float64 square root, as does the native kernel. This is
agreement with Mojj's approximation, not a correct-rounding claim for
the mathematical Bessel function.

The [native I1e recurrence](../../../src/mojj/_i1e.mojo) explicitly uses
`fma(t, b0, -b1) + c`. Disabling automatic contraction does not disable
that FMA. The exact I1e adapter therefore additionally requires its
computed coordinate to belong to `{0, -2, -1, -0.5, 0.5, 1, 2}`. These
coordinates multiply the recurrence's normal-range states exactly, so
rounding the product separately loses no residual before subtraction.
This small domain includes both intervals, interior inputs, the split at
eight, signed inputs, zero, subnormal inputs, and very large finite inputs.
For example the lower inputs `2, 3, 4, 5, 6, 8` give `-1, -0.5, 0, 0.5,
1, 2`; upper inputs `16` and `32` give `0` and `-1`. The guard checks the
computed coordinate exactly, rather than inferring it from a decimal
spelling. I1e with an arbitrary coordinate is outside the claim.

The enforced arithmetic counterexample uses `e = 2^-27`, `t = 1 + e`,
state `[1-e, 1, 0]`, and coefficient zero. The split step produces positive
zero; the fused step produces `-2^-54`. Thus an arbitrary FMA step cannot
be replaced by this split phrase. This witness concerns the recurrence
operation, rather than asserting that this state occurs in a Bessel table.
The runner also prints the unguarded table-specific comparison at I1e
input `1.5` (coordinate `-1.25`). That diagnostic does not require a
platform-specific mismatch to pass. Every asserted native I1e comparison
is inside the admitted coordinate set. Both I0e and I1e are compared in
optimized and recursive Expr modes with automatic contraction off;
the native I1e side still executes its explicit FMA. No contraction-on
equivalence is asserted or tested by this trial.

## Constants, scope, and replay

The construction retains all 109 Float64 coefficient atoms: 30 and 25
from `_I0E_A`/`_I0E_B`, and 29 and 25 from `_I1E_A`/`_I1E_B`.
They are imported verbatim and copied into a noun; deriving them is outside
this trial. The phrase also uses record/state indices `0, 1`, rank controls
`0, 1`, zero padding and seed atoms, and the numerical constants `0.5`,
`2`, `8`, and `32` used by the recurrence, interval guard, and transforms.
The adapter supplies fixed zero/one results at zero. Keeping these data
and host dispatch costs visible is part of the construction.

The replay asserts storage, shape, and bits for 31 I0e and 27 admitted
I1e scalars in both Expr modes, plus unchanged inputs and the guards.
Its I0e fixtures cover neighbors of eight, both signs, tiny inputs, and
the largest finite magnitudes. Its I1e fixtures cover every admitted
coordinate in the lower interval and several in the upper interval.
The typed adapter rejects integers, arrays, infinities, and NaNs even
though the native words support broader inputs. Malformed storage,
allocation and exception behavior, modifier substitution, NaN payloads,
and FP exception flags are outside the equivalence claim. The materialized
records have different storage costs from the scalar native loops; no
performance improvement is claimed. No library primitive, evaluator rule,
or optimizer recipe is added.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/clenshaw.mojo
```
