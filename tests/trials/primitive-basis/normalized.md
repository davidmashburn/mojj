# Normalized exponentials with one maximum kept separate

[normalized.mojj](normalized.mojj) builds point-free stages
for the bare vector forms of three Float64 words. These are bounded
derivations: a short tail lets `numpy.sum` reproduce the native
compensated accumulation without implementing that loop.

| Native word | Phrase | Exact vector domain |
| --- | --- | --- |
| `scipy.special.softmax` | `probabilities` | Length 1–3, finite maximum, no NaNs, and each finite input's difference from the maximum finite and exact |
| `scipy.special.log_softmax` | `logProbabilities` | The same domain |
| `scipy.special.logsumexp` | `logTotal` | Length 0–3, no NaNs; infinities allowed |

The first two domains permit negative infinity among the other values.
Their finite gaps must remain finite and exact; subtracting
`_1.0e_16` from `_40.0`, for example, rounds and falls outside that
claim. The log-sum-exp domain has no exact-subtraction restriction.
All inputs are canonical, owned, one-dimensional Float64 nouns with
successful allocation. Softmax and log-softmax return the input shape;
log-sum-exp returns a scalar.

## Separate the first maximum from the tail

```text
negativeInfinity is _1.0: divide 0.0:
padded is identity append negativeInfinity
peakIndex is numpy.argmax of padded
peak is peakIndex gather padded
others is ((iota of tally) unequal peakIndex) copy identity
splitPeak is peak append others
gaps is right minus (head of left)
tailWeight is numpy.sum of numpy.exp of (behead minus head)
probabilities is (numpy.exp of gaps) divide (increment of tailWeight of left)
```

Bind `parts is splitPeak source`, then evaluate `parts probabilities source`.
Read this as “find the first maximum, exclude that one position, and
divide each shifted exponential by one plus the other weights.” The
maximum's weight is one. Subtracting it before exponentiation avoids
forming the enormous exponentials of `1000.0 1001.0 1002.0`.
An index mask removes just one maximum, keeping other tied maxima and
the original tail order. Gathering the first maximum also preserves
the native choice when negative and positive zero tie; `numpy.max`
would choose positive zero instead.

The appended negative infinity supplies a maximum for an empty vector.
It is never a tail term. This padding is needed by `logTotal` below;
it does **not** extend the other two domains to empty vectors. Native
softmax and log-softmax reject an empty reduction, while these phrases
would return empty vectors.

The [native normalization](../../../src/mojj/scipy_softmax.mojo) sums the
other weights with compensation, then adds one. With at most two
other weights, the compensation starts at zero and cannot change the
final sum. `numpy.sum` uses the same addition order at these lengths.
The native exponential also applies a fused correction for the part
lost when subtracting the maximum. Exactly representable finite gaps
make that residual zero. Exponentiating a negative-infinity gap gives
zero and skips the correction in the native loop.

## Keep a small log-probability at the maximum

```text
tailShift is 512.0: times ((less bind 0.0) of (plus bind 512.0) of numpy.max of padded)
shiftedSum is (numpy.sum of numpy.exp of plus) times (numpy.exp of negate of left)
scaledWeight is tailShift shiftedSum identity
logWeight is numpy.log1p of scaledWeight of (behead minus head)
logProbabilities is gaps minus (logWeight of left)
```

Apply the last verb as `parts logProbabilities source`, where
`parts is splitPeak source` puts the first maximum at the front and
keeps the other samples in order. The original vector on the right
keeps the output in input order. These named intermediate nouns keep
each expanded expression within the parser's 512-byte limit.

Read the final line as “subtract the log of one plus the tail from
each gap.” For `0.0 _40.0`, adding the tail to one rounds to one,
but `log1p` retains its small positive correction. The maximum's log
probability is consequently a small negative value. Taking the log of
the rounded probabilities would lose it.

If every tail gap is below `-512`, add `512` before exponentiation,
sum, then multiply by `exp(-512)`. This is the native rescaling order.
For `0.0 _745.5 _745.5`, each unshifted tail exponential rounds to
zero, but the two shifted weights together recover the smallest
positive Float64 tail. The maximum's log probability is its negative.
The softmax probabilities still have two zero tails, because that
native path does not rescale.

Taking the maximum of the rounded tail gaps gives the same shift
decision as subtracting the peak from the second largest sample.
Subtraction of a fixed finite origin is monotone, even with rounding.
The padded maximum of an empty tail is negative infinity. Mojj's
ordinary Float64 comparisons use relative tolerance. Comparing the gap
directly with `-512` would treat adjacent values as equal and miss a
required shift. Instead, add `512` to the rounded gap and compare the
result with zero. This sign test is exact, including a negative-infinity
gap; the threshold translation is exact close to the boundary. The fixtures use
`numpy.nextafter` to approach `-512` from both sides and include the
boundary itself.

## Change the origin near zero

```text
nearZero is (less_equal bind 0.0) of (minus bind 0.5) of abs of head
origin is nearZero gather (head append 0.0:)
summarize is head append (scaledWeight of (behead minus origin))
aroundPeak is head plus (numpy.log1p of tail)
aroundZero is numpy.log1p of ((numpy.expm1 of head) plus tail)
useZero is nearZero and ((unequal bind 0.0) of tail)
finiteLogTotal is useZero gather (aroundPeak append aroundZero)
logTotal is (numpy.isfinite of head) gather ((0.0: plus head) append finiteLogTotal)
```

Starting from the same `parts`, bind `weights is summarize parts`
and evaluate `logTotal weights`. The two weights are the peak and
the rescaled sum of the other exponentials.

Away from zero, read `aroundPeak` as “add the maximum to the log of
one plus the shifted tail.” When the maximum's magnitude is at most
`0.5`, use zero as the exponential origin instead. `aroundZero` then
evaluates `log1p(expm1(peak) + tail)`. This keeps cancellation around
`sum(exp(input)) = 1` in the small increment passed to `log1p`.
The fixtures `_0.25 _1.5` and `_1.0e_16 _40.0` exercise this branch.
The [native log-sum-exp](../../../src/mojj/scipy_logsumexp.mojo) makes
the same origin choice, rescaling decision, and zero-tail exception.

Here too, subtract `0.5` from the maximum's magnitude before comparing
with zero. This gives the native inclusive boundary exactly, whereas
a direct tolerant comparison would also accept nearby magnitudes
above `0.5`. Both neighbors and the boundary are included for positive
and negative `0.5`. The shift uses the maximum rounded gap from
the chosen origin, as in the log-probability calculation. The test
for nonzero tail weight distinguishes even the smallest subnormal.

A nonfinite peak selects `0.0 + peak` directly. Empty and
all-negative-infinity vectors give negative infinity, and a positive
infinity gives positive infinity. With only one finite sample the tail
is empty or all negative infinity. Its weight is zero, so `aroundPeak`
adds positive zero, just as the native early return does. This also
converts negative zero to positive zero. Unused candidates may contain
NaNs or infinities.

## Limits and comparisons

These phrases do not establish bit equality for four or more elements.
Starting with three tail weights, native compensated summation can
disagree with `numpy.sum`, whose longer reductions also use pairwise
grouping. The softmax phrases additionally omit the native subtraction
residual and fused exponential correction. A mathematically equivalent
unshifted sum, a left fold, or `log(sum(exp(input)))` does not resolve
those differences. No general removal of these three native words is
claimed.

NaN inputs are outside the exact domains. Native softmax returns all
NaNs for a NaN or positive infinity, and for an all-negative-infinity
vector. Native log-softmax gives NaNs at positive infinities and
negative infinity elsewhere, unless an input NaN takes precedence;
all-negative-infinity inputs give NaNs. Those two exceptional policies
are not implemented here. Native log-sum-exp returns a canonical NaN
for any NaN input; this phrase does not normalize its payload or sign.
Explicit axes, other ranks or dtypes, malformed storage, signaling
NaNs, matching diagnostics, and equal allocation limits are unverified.
Floating-point status flags and trapping modes are also unverified:
eager unused candidates can evaluate invalid arithmetic before selection.
The phrases materialize intermediate vectors.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/normalized.mojj
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/normalized.mojj
```

The first 41 blocks compare each phrase with its native word. Nine
additional blocks check the shifts and masks themselves. On boundary
inputs an incorrect branch can still round to the same final bits.
Fixtures cover short vectors, tied and signed-zero maxima, large
offsets, near-zero cancellation, tiny and underflowing tails, finite
inputs with overflowing gaps, and the stated negative-infinity,
positive-infinity, and empty log-sum-exp cases. Adjacent Float64
witnesses straddle the `-512` and both signed `0.5` boundaries.
The compiled command checks shape, dtype, Float64 bits, and optimized versus unoptimized
evaluation. Display agreement alone does not establish those bits.
