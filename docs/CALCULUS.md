# Symbolic calculus with point-free verbs

Use `mojj math` to see the formula for a verb. Add `--at` to evaluate the
same formula. For a function of two coordinates, `left` selects the first
and `right` selects the second. The phrase below squares the first and
multiplies by the second, giving x²y.

```console
$ bin/mojj math --dim 2 '((square of left) times right) gradient'
[((x + x) * y), (x * x)]
$ bin/mojj math --dim 2 '((square of left) times right) gradient' --at 2 3
[12.0, 4.0]
$ bin/mojj math --dim 2 '((square of left) times right) hessian' --at 2 3
[[6.0, 4.0], [4.0, 0.0]]
```

The command accepts a single phrase or a file of definitions followed by
one query. Use `--file -` for standard input. Give the dimension explicitly
when there is more than one coordinate. Slots start at zero and print as
x, y, z, then x3, x4 and so on. Brackets in the display show result shape. They are
not list syntax.

## Declare what is unknown

```console
$ printf 'symbolic f\nsymbolic g\n(f of g) derivative\n' | bin/mojj math --file -
(f'(g(x)) * g'(x))
$ printf 'symbolic u 2\nu gradient\n' | bin/mojj math --dim 2 --file -
[D0(u)(x, y), D1(u)(x, y)]
```

A declaration introduces a scalar function of the given arity, defaulting
to one. Its derivatives are formal, assuming the derivatives used exist.
`D1(D0(u))` takes partial 0 first, then partial 1. The two orders stay
distinct. Use `name is phrase` for a known verb. Definitions refer only to
earlier names and built-ins. Each command has its own scope. An undeclared
word is an error.

Postfix operations bind to the immediate verb. `square derivative of sin`
computes 2 sin(x). `(square of sin) derivative` also multiplies by cos(x).
Likewise `times gradient of (right collect square)` evaluates the gradient
of multiplication at (x, x²), yielding [x², x]. Differentiating the
composition `(times of (right collect square)) derivative` gives 3x².

## Choose the result shape

| Phrase | Input verb result | Result over n coordinates |
| --- | --- | --- |
| `f derivative` | Any, n = 1 | Same shape |
| `f partial i` | Any | Differentiate every entry along i |
| `f gradient` | Scalar | n entries in slot order |
| `f hessian` | Scalar | n × n, partial i followed by partial j |
| `F jacobian` | m-vector | m × n, row i is the gradient of output i |
| `F divergence` | n-vector | Sum of the diagonal of the Jacobian |
| `F curl` | 3-vector, n = 3 | Right-handed 3-vector |
| `f integral i` | Scalar polynomial in i | Scalar family, i optional for n = 1 |

Each arm of `collect` receives the same coordinates. Adjacent collections
extend one leading axis, including across parentheses. Naming a vector
finishes the collection. Given `pair is left collect right`, the phrase
`pair collect pair` produces two rows. Two gradients also supply two rows. A scalar alongside a gradient fails shape
checking. There is no padding or broadcasting.

```console
$ bin/mojj math --dim 2 '(times collect (square of left)) jacobian' --at 2 3
[[3.0, 2.0], [4.0, 0.0]]
$ bin/mojj math --dim 3 --file examples/calculus.poem --at 2 3 5
[-3.0, -5.0, -2.0]
```

The [field example](../examples/calculus.poem) uses `i bind gather` to
select coordinate i. It forms (xy, yz, zx) and takes its curl. Change the
query to `field divergence` to obtain x + y + z.

## Keep the whole integral family

```console
$ bin/mojj math --dim 2 'times integral 0'
(((y * (x * x)) / 2) + C(y))
$ bin/mojj math --dim 2 'times integral 0 partial 1'
(((x * x) / 2) + C'(y))
$ bin/mojj math --dim 2 'times integral 0 partial 0' --at 2 3
6.0
```

The arbitrary function can depend on every other coordinate, even if the
integrand ignores them. In one dimension it prints as C. Each integral
site gets its own choice (C, C2, …) per arity. Naming a family once and
reusing it shares that choice. Repeated integration retains earlier
choices, so integrating a constant C contributes C times x.

The integrator recognizes polynomial structure up to degree 32 in the
selected coordinate. A coefficient can include `sin` or an unknown function
of another coordinate. It rejects `sin integral` and calls that depend on
the integration coordinate. Numeric evaluation fails if any needed term
still contains an unknown function, one of its derivatives or a free C.
There is no implicit value for C or boundary-condition solver.

## Integrate between bounds

```console
$ bin/mojj math 'square integrate 0 1'
(1 / 3)
$ bin/mojj math 'times integrate axis 0 from 0 to 2'
(x * 2)
$ bin/mojj math 'times integrate axis 0 from 0 to 2 integrate 0 3'
9
```

`integrate a b` turns a unary polynomial into a constant verb. Reversing
the bounds negates the integral. The same primitive is evaluated at both
ends, so its new C cancels. Earlier free constants survive when needed.
For example, `square integral integrate 0 1` gives C + 1/12.

An explicit axis consumes one coordinate. Give `--dim` the number left
over. In the second example the integrand is xy, and the surviving y
becomes the new x. The result can feed another integration, a derivative,
or an ordinary composition. Use the short form for the last coordinate.
Both forms require a polynomial in the removed coordinate.

## Use a finite Taylor polynomial

```console
$ bin/mojj math 'square taylor 1 around 2'
(4 + (4 * (x - 2)))
$ bin/mojj math --dim 2 'times taylor 2 around 1 2' --at 3 5
15.0
$ bin/mojj math 'sin taylor 7 integrate 0 1'
(3707 / 8064)
```

`taylor d` retains terms through total degree d, including mixed terms.
The center defaults to the origin. Supply one number per coordinate after
`around`. The degree must be an integer from 0 through 12. Graph limits
and a budget of 2,048 Taylor terms also apply. With `symbolic f`, the
coefficients of `f taylor 3` involve f(0) through f'''(0), formally assuming
the required smoothness. The last example integrates the degree-seven
polynomial exactly. It makes no claim about an infinite series or the
error in approximating the integral of sine.

## Sum over integer indices

```console
$ bin/mojj math 'square summation 0 4'
14
$ bin/mojj math 'square difference'
((2 * x) + 1)
$ bin/mojj math 'square antidifference difference'
(x * x)
```

`difference` takes f(x+1) − f(x). For polynomials, `antidifference`
solves the inverse problem on the integer lattice and includes an
arbitrary C. `summation` chooses the solution that vanishes at zero.
At a nonnegative integer n, `square summation` and `sum of square of iota`
both sum the squares from 0 through n−1. The calculus parser recognizes
this reduction over a scalar polynomial applied to each index. A prefix
formula evaluated elsewhere gives its polynomial extension.

`summation a b` uses integer bounds a ≤ b, includes a and excludes b.
Equal bounds give zero. For example, `square summation _3 1` includes
−3, −2, −1 and 0. Summation and antidifference require polynomial input.
Forward differences also work on sine, cosine and symbolic calls.

## Ask for a local limit

```console
$ bin/mojj math '(sin divide right) limit 0'
1
$ bin/mojj math '((1: minus cos) divide square) limit 0'
(1 / 2)
$ bin/mojj math 'reciprocal limit 0 fromLeft'
-infinity
$ bin/mojj math 'reciprocal limit 0'
does not exist
$ printf 'symbolic f\nf limit 0\n' | bin/mojj math --file -
undetermined
```

The default is two-sided. Use `fromLeft` or `fromRight` for a single
side. The evaluator substitutes a finite point into a continuous unary
expression. For `reciprocal` or a fork with `divide` in the middle, it
compares successive derivatives of numerator and denominator through
order 12. At a pole, the sign and parity of the leading terms determine
the two sides. This works even when the original quotient has a hole.

Only finite answers compose and accept `--at`. Opposite infinities
give `does not exist`. Unknown continuity, an undecidable leading
coefficient or an exhausted derivative search gives `undetermined`.
The search uses no numerical tolerance. General variable division,
multivariate limits, infinite bounds and infinite sums remain outside
this subset.

## Use from Mojo

```mojo
import mojj as jj

def main() raises:
    var formula = jj.calculus("times gradient", dim=2)
    print(formula.describe())  # [y, x]
    print(formula.at([2., 3.]).as_floats())  # [3.0, 2.0]
```

`jj.calculus` builds a `jj.Formula` once. Each `at` call returns a real
`Noun` with the result shape above. The CLI prints numeric results as JSON.
The native parser shares Poem's train rules. The math vocabulary is local
to this entry point. Ordinary sessions, `Expr`, [array autodiff](AUTODIFF.md)
and `numpy.gradient` on sampled data retain their existing meanings.

The supported scalar operations include constants, projections, addition,
subtraction, multiplication, division by a nonzero numeric literal,
negation, increment, decrement, double, halve, square, sine and cosine.
Use scalar forks, hooks, literal binds, reflex and `of` to compose them.
A vector intermediate in `of` supplies the outer verb's ordered arguments.
General array ranks, imports and arbitrary session expressions are outside
this subset.

Rules describe real calculus. Integer constants and their arithmetic
use reduced fractions with checked machine-sized numerators and positive
denominators. Overflow raises an error. Input literals still pass through
Float64, with integer literals restricted to the consecutive exact range.
Nonintegral literals and point evaluation use Float64.
Algebraic identities can remove operations before evaluation. There is
no guarantee of matching the rounding or intermediate overflows of a
different evaluation order. Inputs and evaluated results must be finite.
Formulas have 1–16 coordinates and collections have at most 16 arms.
Programs allow 16 KiB, 64 nonblank lines including the query and 512 ASCII
bytes per nonblank line. Parser, expansion, graph and display limits also
apply. Run `pixi run test-calculus` for the native and command-line checks.
