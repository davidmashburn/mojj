# What should an integral return?

For the [Poem trial](../plans/symbolic-phrases.md), show every free
constant when the reader asks for **all** antiderivatives. For callers who already have initial data,
try returning a callable Mojo member directly. Exposing the result as a Poem
verb would be a further step. The same two polynomials expose the difference.

| Input | One choice | All choices | Selected by the [initial data](anchoring/README.md) |
| --- | --- | --- | --- |
| $p'=2x$ | $x^2$ | $x^2+C$ | $p(3)=11$ gives $x^2+2$ and $p(5)=27$ |
| $q''=x$ | $x^3/6$ | $x^3/6+C_1x+C_2$ | $q(6)=42$, $q'(6)=19$ give $x^3/6+x$ |

These are mathematical results on the real line. The checks below
distinguish executable examples from source readings.

## J returns a verb

The calculus add-on's [`deriv`](https://github.com/jsoftware/math_calculus/blob/ae19225516916781ab0449a39f402bf01749c4dd/calculus.ijs#L15-L35)
integrates for negative orders. Its [polynomial rule](https://github.com/jsoftware/math_calculus/blob/ae19225516916781ab0449a39f402bf01749c4dd/calculus.ijs#L355-L368)
inserts a zero constant. Thus `+: deriv _1` and `] deriv _2` predict the
first result column, up to rounding. This is source inspection only.
The [older textbook's `d.`](https://www.jsoftware.com/docs/help806/learning/23.htm)
gave a spelling error in Mojj's pinned J 9.6.3 without a profile.

We tested J's [polynomial operations](https://jsoftware.com/docs/archive/jforc/applied_mathematics_in_j.htm)
on that runtime. Dyadic `p..` takes the constant coefficient on the left.
Binding the coefficients to `p.` makes a callable verb.

```j
I =: 0&p..
A =: (I 0 2)&p.
P =: (11 - A 3)&+ @ A
P 3 5                       NB. 11 27
I p.. 2 0 1                 NB. 0 0 1
0 p.. 1 p.. 0 1x            NB. 0 1 0 1r6
```

The middle calculation differentiates $x^2+2$ then integrates with zero
constant. It recovers $f(x)-f(0)$, losing the 2. The last line supplies
both choices explicitly and uses extended integers for an exact sixth.

## Wolfram Language makes the family optional

[`Integrate`](https://reference.wolfram.com/language/ref/Integrate.html#1017582419)
omits arbitrary constants by default. With `GeneratedParameters -> C`,
the manual [works the repeated integral of $x$](https://reference.wolfram.com/language/ref/Integrate.html#1399037973)
in one call. Applying that option to $2x$ likewise predicts $x^2+C_1$.
The [index rule](https://reference.wolfram.com/language/ref/Integrate.html#92785866)
accounts for existing parameters in the input. It does not establish
fresh identities across independent calls. The Wolfram examples were not executed.

## NumPy selects a callable polynomial immediately

We ran [`Polynomial.integ`](https://numpy.org/doc/stable/reference/generated/numpy.polynomial.polynomial.Polynomial.integ.html)
in NumPy 2.5.5. With `P = numpy.polynomial.Polynomial`,
`P([0,2]).integ(k=[11], lbnd=3)(5)` gave 27.
`P([0,1]).integ(2, k=[19,42], lbnd=6)` gave value 42 and slope 19
at 6. Omitting 42 gave value **zero** there with the same slope.
The order follows successive integrations, reversing Poem's value then slope.

J and NumPy challenge the need to construct a symbolic family just to
evaluate an anchored curve. Test that shorter path beside the family API.
Keep the family for a different question. If two curves inherit a still
unknown slope, can choosing it for one constrain the other?
