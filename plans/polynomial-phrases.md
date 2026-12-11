# Polynomial phrases and derivatives

Checked polynomial extraction, derivative coefficients, Horner evaluation, and a scoped ArrayGrad callback for row logsumexp landed. General symbolic rewriting and user-defined reverse-rule registration remain open. [December 11 implementation and remaining work](december-11-implementation.md).


Proposed December 10, 2026 against [main at 81c103d](https://github.com/davidmashburn/mojj/tree/81c103daace6296c3396cdb31ddce101e18ac2a4). Give an author who knows a scalar phrase represents a polynomial a way to extract, inspect, differentiate, and reuse that polynomial. Start with a runnable trial using the current parser. The equations below are mathematical notation. Public syntax can follow the trial.

## First slice

1. Parse a one-variable scalar phrase and walk its authored tree. Accept the variable, integer constants, addition, subtraction, and multiplication. Express squaring by multiplication, or recognize the existing square word as a spelling of that operation. Preserve the original phrase and description. The current optimizer already keeps the authored tree separately from its execution rewrites. [Optimizer](https://github.com/davidmashburn/mojj/blob/81c103d/src/mojj/_optimizer.mojo)
2. Produce a nonempty vector of checked Int64 coefficients in ascending powers. The variable gives `[0, 1]`. Align degrees for addition and subtraction and convolve coefficients for multiplication. Trim trailing zeros and represent zero as `[0]`. Check coefficient arithmetic and bound degree and allocation before expansion. Reject unsupported words, additional variables, or an exceeded bound with the source location and reason. The trial may reject an overflowing intermediate even if later cancellation would fit.
3. Differentiate the vector using existing array operations: drop the constant and multiply each remaining coefficient by its original degree. Handle constants explicitly with the canonical zero result. Try writing this as a readable Mojj phrase before introducing a primitive. J's coefficient derivative and its derivative of a verb offer separate precedents. [J polynomial calculus](https://www.jsoftware.com/docs/help701/jforc/applied_mathematics_in_j.htm) · [J derivative](https://www.jsoftware.com/docs/help806/dictionary/ddcapdot.htm)
4. Evaluate the resulting coefficients by Horner's rule. Keep extraction explicit and reusable across inputs. The author chooses polynomial evaluation semantics. Ordinary evaluation of the source keeps its rounding, intermediate overflow, and error behavior.

## Acceptance examples

| Input | What to check |
| --- | --- |
| `(x + 1)² − x²` | Extract `[1, 2]`, differentiate to `[2]`, and reuse the extracted vector at multiple points. |
| `3 + 2x + 5x²` | Extract `[3, 2, 5]` and differentiate to `[2, 10]`. Include zero, constants, and complete cancellation. |
| Small generated expression trees | Compare coefficients and derivatives with an independent exact-integer oracle. Check evaluations on signed inputs. Cover repeated subexpressions, coefficient overflow during extraction and differentiation, and the degree limit. |
| Unsupported scalar call or second variable | Report the offending part of the phrase. Check that attempting extraction leaves its normal evaluation and description intact. |
| Binary64 at `x = 2⁵³` | In separate rounded operations, `x + 1` rounds to `x`, so the original difference of squares returns zero. Horner evaluation of `[1, 2]` returns `2⁵⁴`, one below the exact integer result. Record both contracts. |
| `(x − 1)²⁰` near its root | At `x = 1 + 2⁻¹⁰`, the exact value is `2⁻²⁰⁰`. Compare factored and expanded evaluation against that oracle. Cancellation can dominate Horner evaluation of the expanded coefficients. |

## When is it faster?

Time extraction and derivative construction separately from evaluation. Compare the original compiled phrase, the prepared coefficient evaluator, and a hand-written implementation of the simplified expression with the same inputs, compiler flags, and result consumption. Include cold single use, repeated use, and the near-root factored control. Report time per evaluation, batch size, numerical error, and the measured reuse count at which preparation pays for itself, if any. Matching a hand-written simplified loop while beating the original would already be useful.

## Follow-up for general verbs

The scalar modifier shipped independently of coefficient extraction. `(square of sin) derivative` produces a composable scalar verb for `2 sin(x) cos(x)`. The parser derives the tree for native Mojo literals and for Python's prepared scalar phrases. The rules cover scalar constants, identity, increment and decrement, selected elementary functions, sums, products, and composition. Unsupported leaves report a source location. Syntax nodes can be shared. Benchmarking repeated evaluation and accepting author-supplied rules for wrapped functions remain open. [Scalar semantics](https://github.com/davidmashburn/mojj/blob/9ecf3c55154d48e7a1f671c9c73f1066542f08f4/docs/SYNTAX.md) · [Analytic checks](https://github.com/davidmashburn/mojj/blob/9ecf3c55154d48e7a1f671c9c73f1066542f08f4/tests/test_scalar_derivative.mojo).

## When to transform an expression

Use the same bounded rules when a literal Mojo phrase is compiled and when Python prepares a runtime phrase. Derive once when the expression and its mathematical assumptions are known, then reuse the result on new inputs. Compare build time, preparation latency, tree size, and repeated execution separately. For instance, replacing the real-valued `sqrt(x²)` by `x` requires a nonnegative input; machine evaluation also has rounding and overflow to account for.

A noun-producing subexpression can still be visible to the optimizer within its sentence. Once a session noun assignment stores the result, later reads see the value; the defining tree cannot be recovered from that value. A named verb already provides a transformable computation for this trial. Revisit quotation if authors need to manipulate a complete sentence as data, including how its free names bind. User-written rules on verb trees would be a smaller first experiment. [Session semantics](https://github.com/davidmashburn/mojj/blob/81c103d/docs/CLI.md) · [Optimizer](https://github.com/davidmashburn/mojj/blob/81c103d/src/mojj/_optimizer.mojo)

## An array derivative trial

The Float64 array trial shipped as `ArrayGrad`. The caller supplies one forward sentence with named inputs. `gradient` seeds a scalar loss with one, and `pullback` takes an explicit array seed. Reverse rules cover elementwise arithmetic, square, halve, tanh, total sum, matrix multiplication, and shared row bias. A deterministic rectangular layer checks the input, weight and bias gradients against exact values. A two-layer XOR training run checks every input and parameter against centered finite differences, with a maximum absolute discrepancy of 1.98 × 10⁻¹¹ or less. After 1,000 gradient-descent steps the loss falls from 0.796 to 1.02 × 10⁻³⁰ or less and all four labels are correct. [Array gradient API](https://github.com/davidmashburn/mojj/blob/9ecf3c55154d48e7a1f671c9c73f1066542f08f4/docs/AUTODIFF.md) · [Training and gradient checks](https://github.com/davidmashburn/mojj/blob/9ecf3c55154d48e7a1f671c9c73f1066542f08f4/tests/trials/xor-network/xor.mojo).

A separate [two-file XOR program](https://github.com/davidmashburn/mojj/blob/9ecf3c55154d48e7a1f671c9c73f1066542f08f4/examples/algorithms/xor/README.md) demonstrates an imported dense layer with explicit weights. Training uses compile-time sentence literals in Mojo. A general neural-network library, custom backward rules and data-dependent graphs remain open. No training-speed comparison was made.

The planning check reproduced the two binary64 examples with separate multiply and add in Python. Coefficient extraction, its numerical behavior in Mojo, and the break-even measurements above remain proposed.
