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
