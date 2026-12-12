# Differentiate an array sentence

`ArrayGrad` takes an ordinary Mojj noun sentence as a compile-time literal.
Bind its input names to Float64 nouns. The gradient has the same names, and
each entry has the shape of its input. For the sum of squares the gradient is
twice the input.

<pre data-mojj="mojo"><code>from mojj import ArrayGrad, Bindings, Expr

def main() raises:
    var inputs = Bindings()
    inputs.assign("samples", Expr["<em>1.0</em> <em>2.0</em> <em>3.0</em>"].value())
    comptime Energy = ArrayGrad["numpy.sum square samples"]
    print(Energy.value(inputs).as_float())                         # 14.0
    print(Energy.gradient(inputs).lookup("samples").as_floats())   # [2, 4, 6]</code></pre>

Use `gradient(inputs)` for a scalar result. For an array result, call
`pullback(inputs, seed)` with a Float64 seed of the same shape as the result.
This computes the gradient of the inner product of the seed and the result.
A repeated name receives the sum of its contributions. Literal operands are
constants. Rebinding an input changes the next evaluation.

The compiler chooses reverse rules from the parsed sentence. Each call
evaluates the forward intermediates with the current bindings, then applies
the chosen rules in reverse. The derivative follows the real-valued formulas
for these operations. Rounding still affects their numerical evaluation.

| Sentence operation | Supported form |
| --- | --- |
| `plus`, `minus`, `times` | Dyadic, with Mojj prefix agreement. Gradients sum over the axes on which an operand was extended. |
| `matmul` | Two Float64 matrices. |
| `plus rank 1` | Matrix on the left and a shared feature-bias vector on the right. |
| `square`, `halve`, `numpy.tanh` | Elementwise monads. |
| `numpy.sum` | Sum across all axes. |

Parentheses group operations as in other noun sentences. An unsupported
operation in the backward pass produces a compilation diagnostic. File imports
belong to the Mojj CLI. A Mojo caller can compose sentence literals at compile
time and reuse the resulting type. For a scalar verb, see
[phrase syntax](SYNTAX.md).

The [XOR trial](../tests/trials/xor-network/xor.mojo) puts a matrix product,
a shared bias and a tanh activation into one loss. It checks a rectangular
layer against exact gradients and checks every input to the full loss against
centered finite differences before updating the weights. Run it with
`pixi run test-xor-network`.

## Supply a row-logsumexp backward rule

Native Mojo callers can opt in to one additional unary reverse rule with
`ArrayGrad[source, logsumexp_axis1_backward=rule]`. The optional compile-time
parameter has type `Optional[def(Noun, Noun) raises thin -> Noun]` and defaults
to `None`. It applies only to the exact operation
`scipy.special.logsumexp axis 1` within that specialization's sentence.
The original forward operation still runs; the callback receives its input
and the actual output cotangent after downstream reverse rules have run.
It returns the input cotangent, which must be Float64 and have exactly the
input's shape. ArrayGrad checks both before propagating it upstream.

<pre data-mojj="mojo"><code>import mojj as jj

def row_backward(logits: jj.Noun, seed: jj.Noun) raises -&gt; jj.Noun:
    if logits.rank != 2:
        raise Error("row_backward expects matrix logits")
    # Prefix agreement extends a row seed over the trailing class axis.
    return jj.Expr["<strong>times</strong>"].dyad(jj.scipy_special_softmax(logits, 1), seed)

def main() raises:
    var inputs = jj.Bindings()
    inputs.assign("x", jj.Expr["<em>2</em> <em>3</em> <strong>reshape</strong> <em>0.25</em> <em>_0.5</em> <em>0.75</em> <em>_0.375</em> <em>0.625</em> <em>0.125</em>"].value())
    comptime Loss = jj.ArrayGrad[
        "numpy.sum square (scipy.special.logsumexp axis 1 (x times 2.0))",
        logsumexp_axis1_backward=row_backward,
    ]
    print(Loss.value(inputs).as_float())
    print(Loss.gradient(inputs).lookup("x").as_floats())</code></pre>

This function asserts the real-valued identity
`dlogits[i,j] = seed[i] * softmax(logits, axis=1)[i,j]` for matrix logits. With three axes, the seed also has a trailing axis.
Prefix agreement can then scale the wrong entries even when the gradient has
the expected shape. The example checks the rank before multiplying.
The author is responsible for that identity and for checking any narrower
input domain their rule requires. ArrayGrad's dtype and shape checks do not
establish derivative correctness or reject nonfinite cotangents. Exceptions
from a supplied rule propagate to the caller.

Supplying the callback does not install a global rule, affect another
`ArrayGrad` specialization, or enable other operations, omitted axes, or other
axis values (including equivalent negative axes). Each matching node in that
sentence uses the supplied function. Existing `ArrayGrad[source]` behavior
and unsupported-rule diagnostics remain unchanged. `value` never calls the
backward rule. Root seeds retain the existing Float64/result-shape checks;
`gradient` still requires a scalar result. Repeated input names accumulate
their contributions from both supplied and built-in reverse rules.

Run `pixi run test-array-grad` for the native composition, rejection, and
retained-default tests. The supplied-rule fixture embeds the manual
[array pullback caller](../tests/trials/array-pullback-rule/README.md)'s
rectangular affine graph in a larger sentence. It checks all 17 input atoms
against independent scalar gradients and finite differences, and verifies
that a plausible but incorrect rule disagrees with both.

## Supply scalar slopes through typed composition

Native Mojo callers can associate an opaque `ScalarOp` with an author-supplied
first slope using `Rule[Op, SlopeOp]`. `Chain[Outer, Inner]` composes two such
associations. Both implement `ScalarRule`, whose `Value` and `Slope` members
are ordinary `ScalarOp` types usable by `Compose` and `Map`.

This example wraps the existing `Log1p` operation, which calls libm's `log1p`.
Its author supplies the real-valued identity **log1p'(u) = 1 / (1 + u)**.
Composing it with square gives the smooth residual penalty
**f(x) = log(1 + x²)** and **f'(x) = 2x / (1 + x²)**.

```mojo
import mojj as jj

struct Log1pSlope(jj.ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return 1.0 / (1.0 + x)

    @staticmethod
    def describe() -> String:
        return "log1p_slope"

comptime Log1pRule = jj.Rule[jj.Log1p, Log1pSlope]
comptime SquareRule = jj.Rule[jj.Square, jj.Scale[2]]
comptime Penalty = jj.Chain[Log1pRule, SquareRule]
comptime SquaredPenalty = jj.Chain[SquareRule, Penalty]

def main():
    print(Penalty.Value.apply(2.0))          # log(5)
    print(Penalty.Slope.apply(2.0))          # 0.8
    print(SquaredPenalty.Slope.apply(2.0))  # 1.6 * log(5)
    print(Penalty.Value.describe())         # compose(log1p, square)
```

For rules representing **f** and **g**, `Chain` constructs
`Value = Compose[Outer.Value, Inner.Value]` and the slope
**f'(g(x)) × g'(x)**. Its slope description retains that structure:
`product(compose(log1p_slope, square), scale[2])`. Nesting works with a
composed rule in either position. It computes the first slope of the composed
function; it does not differentiate an existing slope to obtain a higher one.
The supplied value operation and its description stay unchanged, even if the
associated slope is wrong. Each leaf needs an explicit association; an ordinary
`ScalarOp` alone cannot be a `Chain` operand.

The author owns the mathematics and the domain. `Rule` makes an assertion;
the compiler checks the operation types, not the identity, smoothness, or domain
compatibility. `ScalarOp.apply` neither raises for domain violations nor checks
for nonfinite results. Callers must validate inputs as needed and ensure inner
values land in the outer value/slope domain, with suitable intermediates on both
paths. Direct calls, `Map`, and further composition all carry this obligation.

For the example, real `log1p` is differentiable at finite **u &gt; −1**.
The [focused caller](../tests/trials/wrapped-scalar-derivative/README.md)
chooses **−0.5 ≤ u ≤ 16** for the leaf and **−4 ≤ x ≤ 4** for the penalty,
so **x² ∈ [0, 16]** and both paths have finite intermediates. Its entry guard
rejects NaN, infinities, and interval overruns before calling either operation.
These bounds belong to that caller, not the reusable rule types.

These are real first-derivative formulas evaluated in Float64, with ordinary
rounding. Selecting and composing types happens at compile time; numeric
evaluation happens on runtime inputs. There is no body inspection, name lookup,
global registry, domain inference, array gradient, or speed guarantee. The
association is native and explicit; it does not add syntax or supply rules to
the parser's `derivative` modifier or to `ArrayGrad`.

Run `pixi run test-scalar-rules` for the public import, analytic checks,
independent centered differences, nesting, wrong-rule controls, caller-owned
guards, and compile-time type rejections. The same checks accept
`--mojj-root build` through `tests/check_scalar_rules.py` to exercise a
precompiled package consumer; `package-strings-smoke` includes that path.
