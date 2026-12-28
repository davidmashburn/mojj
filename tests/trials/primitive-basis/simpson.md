# Simpson panels and the final interval

[simpson.mojj](simpson.mojj) constructs the bare, unit-spaced
`scipy.integrate.simpson` from gathered samples, arithmetic and
`numpy.sum`. It keeps the arithmetic order in the
[native implementation](../../../src/mojj/scipy_simpson.mojo), including
its separate two-sample rule and even-length correction.

| Callable phrase | Vector length | Result |
| --- | --- | --- |
| `pairSimpson` | 2 | Float64 scalar |
| `oddSimpson` | Odd, from 1 through 4097 | Float64 scalar |
| `evenSimpson` | Even, from 4 through 4096 | Float64 scalar |
| Corresponding `row…Simpson` | Same bound on the last axis | Float64 noun with that axis removed |

The exact domain is well-formed, owned Float64 nouns with finite samples
of magnitude at most `1e300`, successful allocation, and binary64 rounding
to nearest, ties to even. The vector phrases require rank one. The row
phrases require rank at least one and apply the vector phrase to each
last-axis cell. They also cover empty frames such as shapes `0 5` and
`2 0 4`; the integration axis itself must remain nonempty. These bounds
are sufficient conditions for bit equality, rather than tests performed
by the phrases.

## Gather three rows of panel samples

```text
panelStarts is double of iota of floor of halve of decrement of tally
sampleIndices is (0 1 2 bind (plus table)) of panelStarts
sampleRows is sampleIndices gather identity
simpsonPanels is ((head plus (4.0: times (head of behead))) plus tail) of sampleRows
oddSimpson is (0.3333333333333333 bind times) of numpy.sum of simpsonPanels
```

Read this as “start every second sample, gather the left, middle and
right heights, then add left plus four middles plus right.” For seven
samples, the index table is:

```text
0 2 4
1 3 5
2 4 6
```

Each column describes one panel. Keeping the three positions as rows
lets ordinary array arithmetic compute all panels without a cell loop.
The parentheses preserve `(left + (4 * middle)) + right`. The panel
vector goes through the same contiguous Float64 pairwise kernel used
by the native rule, followed by multiplication by the rounded value of
`1 / 3`. `numpy.sum` also supplies the native positive-zero seed.

A singleton creates a `3 0` sample table and no panels, so its area is
positive zero. For an odd vector, this completes the rule. On an even
vector, `oddSimpson` computes only the ordinary panels, ending at the
penultimate sample.

Do not collapse the panel vector into one set of weights on the input.
For `1e16 0 1 0 -1e16`, the two rounded panels are `1e16` and `-1e16`,
so the implemented integral is zero. Applying the familiar weights
`1 4 2 4 1` before summing can retain the middle contribution and change
the answer. Likewise, replacing `numpy.sum` with a generic fold changes
the grouping at eight panels and above. The pairwise kernel changes
again above 128 panels.

## Correct the last interval on even lengths

```text
tailTerms is (0.4166666666666667 0.6666666666666666 0.08333333333333333 bind times) of (_1 _2 _3 bind gather)
tailCorrection is (((plus insert) of curtail) minus tail) of tailTerms
evenSimpson is 0.0: plus (oddSimpson plus tailCorrection)
pairSimpson is 0.0: plus (halve of (tail plus head))
```

The three tail terms are `a = (5/12) * last`,
`b = (2/3) * penultimate`, and `c = (1/12) * third-from-last`.
Their decimal coefficients are exactly the rounded binary64 divisions
used by the native unit-spacing rule. `curtail` leaves exactly two
terms, so `plus insert` computes `a + b` with no grouping ambiguity.
Subtract `c`, add that correction to the ordinary-panel area, then add
positive zero. This reproduces `0 + (area + ((a + b) - c))`, including
its zero-sign normalization.

Two samples use a separate trapezoid. They must add `last + first`
before halving and adding positive zero. In particular, the odd rule
can return negative zero when a small negative panel total underflows
on multiplication by `1/3`; the pair and even rules normalize a zero
result to positive zero. The fixtures exercise these differences using
the least positive subnormal, constructed as `1e-308 * 5e-16` without
an out-of-range decimal exponent.

The `row…Simpson` wrappers use `rank 1` to integrate trailing cells.
For example, shape `2 2 4` produces shape `2 2`. Applying an unwrapped
vector phrase to a matrix would gather leading items and sum all its
panels; it does not express the native default axis. Moving another
axis to the end is also insufficient for a general exact replacement:
the native kernel sums strided panels sequentially, whereas the
contiguous rule uses pairwise summation.

## Bounds and omitted behavior

At the stated maximum length there are at most 2048 panels. A panel's
magnitude is at most about `6e300`, and every partial sum is bounded by
about `1.23e304`. Thus neither the panel arithmetic nor the tail
correction can overflow. Subnormal values and underflow remain in the
domain and retain the written operation order.

This finite-intermediate restriction matters. For the three samples
`1e308 1e308 -1e308`, the gathered formula overflows its middle product.
The native kernel detects a nonfinite area and retries finite samples
with scaled, compensated summation, recovering a finite result near
`1.3333333333333333e308`. The phrase does not implement that recovery.
The example is outside the exact domain and is not asserted equal in
the runnable file.

Other spacing, coordinates, nontrailing axes, NaNs, infinities, scalar
inputs, empty integration axes, non-Float64 inputs, malformed storage,
exception messages and floating-point exception flags are outside the
claim. The phrases do not select a rule by parity or validate these
conditions. They materialize index, sample and arithmetic arrays, so
equal resource limits and performance are also unverified. No new
primitive or compiler recipe is added.

## Check the comparisons

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/simpson.mojj
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/simpson.mojj
```

The 42 source blocks cover singleton and pair edges, both parities,
independent expected values, signed zeros, subnormals, cancellation,
large bounded magnitudes, seven/eight and 128/129 panel boundaries,
the domain's maximum lengths, matrices, rank-three inputs and empty
frames. Every native Simpson call appears only as a comparison.
`--exact` checks dtype, shape and atom bits within each source block;
`--reference` additionally checks each expression against evaluation
with optimization disabled. Display comparisons alone do not establish
bit equality.
