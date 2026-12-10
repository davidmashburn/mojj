# Differentiate an array sentence

`ArrayGrad` takes an ordinary Mojj noun sentence as a compile-time literal.
Bind its input names to Float64 nouns. The gradient has the same names, and
each entry has the shape of its input. For the sum of squares the gradient is
twice the input.

<pre data-mojj="mojo"><code>from mojj import ArrayGrad, Bindings, Expr

def main() raises:
    var inputs = Bindings()
    inputs.assign("samples", Expr["<em>1.0</em> <em>2.0</em> <em>3.0</em>"].value())
    comptime Energy = ArrayGrad["numpy_sum square samples"]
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
| `square`, `halve`, `numpy_tanh` | Elementwise monads. |
| `numpy_sum` | Sum across all axes. |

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
