# Symbolic computing in point-free Poem

**Idea under consideration, December 30, 2026.** Mojj already keeps the
structure of a phrase. What could we learn by giving that phrase an unknown
input? Poem is a candidate language name. The displays and new operations
below are sketches.

## Write the phrase once, read it two ways

```mojj
f is (square of (plus bind 1)) minus square
```

A reader can ask how the argument moves through the fork, or which function
the fork computes. Put the answers next to one another.

```text
phrase   (square of (plus bind 1)) minus square
math     f(x) = (x + 1)^2 - x^2
```

Both squares receive the same original input, and only the left branch
increments it first. The printer introduces `x` to show that sharing. The
programmer need never name it. A misspelled session name should still fail.

The same idea works in reverse. A mathematical result can become an ordinary
Mojj noun or verb. Extracting the polynomial gives the coefficient vector
`1 2`, in ascending powers. Differentiating the verb gives another verb.
A proposed `f derivative roots` would read as “the roots of the derivative
of f.” A reader can follow that without seeing the variable at all.

Names earn their place when choosing an argument changes the question.
For a function of price and time, “differentiate with respect to time”
says something that “differentiate the second argument” leaves the reader to
recover. Try labeled inputs for those cases before adding a general syntax
for equations, quotation or substitution.

## Mathematical output is useful even without simplification

Try `:explain --math f` in the [expression inspector](expression-inspection.md)
first. An ASCII terminal could show the formula above. A typeset view could
show the same tree as $f(x) = (x + 1)^2 - x^2$. Keep the source accessible.
As a test of grouping, compare three existing phrases.

| Phrase | ASCII reading |
| --- | --- |
| `(square of sin) derivative` | `d/dx (sin(x)^2)` |
| `square derivative of sin` | `(D square)(sin(x))` |
| `square of sin derivative` | `((D sin)(x))^2` |

The first view should preserve the operation the author requested. Showing
the derived result is a separate choice. Resolve unary and binary meanings
before printing. Keep a named call when a familiar mathematical symbol would
hide a rank, axis or reduction order. Label any assumed input shape or domain.

For the Moxi Formula Editor, try a small adapter from the same display tree
to [Moxi Math's document constructs](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/docs/math-editor.md#L72-L90).
For example, the fraction in the antiderivative of the identity could use
`frac(scripts(x, ?, 2, ?, ?), 2)`. Moxi also has groups, matrices, sums
and integrals. Its [computation interface](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/docs/math-editor.md#L215-L222)
rejects sum and integral binders. Rendering a formula needs no call to that
interface. Check how an unbounded integral looks with omitted limits before
choosing an encoding. An editable placeholder could suggest missing input.

## What does the constant of integration belong to?

An indefinite integral asks for **all** antiderivatives on an interval.
Even the simplest input forces a choice.

```text
integrate zero          C
integrate identity      x^2/2 + C
integrate again         x^3/6 + C_1*x + C_2
```

Printing “+ C” as a suffix loses the linear term on the next integration.
The first constant has to survive as a parameter. Each independent integration
introduces a fresh one. Two uses of the same chosen antiderivative share its
constant. Subtracting it from itself gives zero. Subtracting two independently
chosen antiderivatives of the same function gives an arbitrary constant.

A minimal experiment could represent a family by a particular verb and a
list of free coefficients with their basis functions. After the second
integration above the basis is `[identity, constant-one]`. Internally track
parameter identity separately from the letters the printer chooses. Keep
exact rational coefficients for this trial. The existing integer polynomial
extractor cannot represent even the coefficient 1/2.

What would a programmer do with the family? Suppose the input is velocity.

```text
velocity                 v(t) = 2t
position                 p(t) = t^2 + C
given p(3) = 11          p(t) = t^2 + 2
displacement from 3 to 5 p(5) - p(3) = 16
```

Mathematically, C ranges over the reals. The [native prototype](../research/family-demo/README.md)
accepts only representable rational data. In this example one initial
condition selects a callable Mojo member. Exposing it as an ordinary Poem
verb is a separate proposal. A numeric call on the whole family would
still need a choice of constant or a symbolic result.
Silently picking zero would erase information. A definite integral already
has bounds and returns the displacement directly. Numerical quadrature of
samples likewise needs no arbitrary constant.

The point-free test is to compose the operations in both orders.
Differentiating the family recovers the integrand. Integrating a derivative
recovers the original function only up to a constant. Anchoring at zero
would give $f(x)-f(0)$ on an interval containing zero. Which of these
answers does a reader expect to be callable immediately?

Start with univariate polynomials on the real line. On disconnected domains
each interval can have its own constant. Integrating with respect to one
variable while holding others fixed can introduce an arbitrary function
of the other variables. Both cases would outgrow a single scalar parameter.

## What the primitive basis could reveal about arrays

Give the [diagonal gather phrase](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/tests/trials/primitive-basis/diagonal-gather.mojj)
a matrix of unknown contents and shape `[m, n]`.

```mojj
sites is iota of (minimum insert) of shape
diagonalIndices is sites plus sites times (tail of shape)
diagonalGather is diagonalIndices gather ravel
```

The shorter axis supplies the output length. For each site
`0 <= i < min(m, n)`, the flat address is `i + i*n`. The math view could
therefore show `result[i] = A[i, i]` and retain the rank-two assumption.
Can the rules for shape, arithmetic and gather recover this without a
special rule for diagonal?

The [neighbor measures poem](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/examples/algorithms/neighbor-measures.mojj)
suggests a second test. Applying `steps` twice gives
`A[i+2] - 2*A[i+1] + A[i]` in exact arithmetic. A proposed `stencil`
operation could return the array `1 _2 1`. Record the valid output range
too. Those three coefficients alone cannot tell us whether the author
dropped, padded or wrapped the endpoints.

Try reverse and transpose next. Count how many phrases the same rules can
explain. Stop at unknowns when the result depends on data. If each new
algorithm needs its own recognition rule, reconsider how much of this
belongs in the primitive basis.

## Which equalities can change execution?

On December 30 I ran the opening verb through both the
[scalar derivative](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/docs/SYNTAX.md#L158-L182)
and [checked polynomial extractor](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/src/mojj/polynomial.mojo#L162-L242)
on `feat/constructive-primitive-basis` at `48e4c5b`. No local edits were
needed. The generated derivative gave 2 at 7. At `1e16` the generated Float64 derivative
gave 0 because adding one rounded back to the input. Differentiating the
extracted coefficients `[1, 2]` gave `[2]`, which evaluated to 2 there.

Even exact integer identities can change failures. The
[diagonal trial](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/tests/trials/primitive-basis/diagonal-gather.md)
records that factoring the address into `i*(n+1)` can overflow on an empty
`[0, Int.MAX]` matrix. The authored phrase never forms `n+1`.

Keep three requests separate. Show the authored computation. Derive a
mathematical result under stated assumptions. Replace an implementation
only when the observable outcomes agree, including failures. The
[polynomial plan](../plans/polynomial-phrases.md) and
[checked rewrite trial](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/tests/trials/lean-checked-polynomial/README.md)
give a starting point for the last question. The math display, integration
families and array interpretations remain proposals.
