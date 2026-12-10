# Polynomial phrases and derivatives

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

If the trial produces useful derived expressions, try a scalar derivative modifier whose result is itself a describable, composable verb. Start with constants, identity, square, sine, products, and composition. For example, the derivative of square composed with sine should evaluate to `2 sin(x) cos(x)`. Check an independent analytic reference, verify composition of the result, and retain shared subexpressions where duplication would inflate the tree. For a [wrapped Mojo function](qualified-library-words.md#wrapping-a-function-and-naming-a-word), accept an explicit derivative rule or identify the unsupported leaf. Keep numerical approximation a separate caller choice. Gradients of array programs, reverse-mode AD, and general symbolic simplification each need their own use case.

## When to transform an expression

Use the same bounded rules when a literal Mojo phrase is compiled and when Python prepares a runtime phrase. Derive once when the expression and its mathematical assumptions are known, then reuse the result on new inputs. Compare build time, preparation latency, tree size, and repeated execution separately. For instance, replacing the real-valued `sqrt(x²)` by `x` requires a nonnegative input; machine evaluation also has rounding and overflow to account for.

A noun-producing subexpression can still be visible to the optimizer within its sentence. Once a session noun assignment stores the result, later reads see the value; the defining tree cannot be recovered from that value. A named verb already provides a transformable computation for this trial. Revisit quotation if authors need to manipulate a complete sentence as data, including how its free names bind. User-written rules on verb trees would be a smaller first experiment. [Session semantics](https://github.com/davidmashburn/mojj/blob/81c103d/docs/CLI.md) · [Optimizer](https://github.com/davidmashburn/mojj/blob/81c103d/src/mojj/_optimizer.mojo)

## An array derivative trial

Build on the existing [linear fit with Adam](https://github.com/davidmashburn/mojj/blob/81c103d/tests/trials/adam-gradient/README.md). Try a tiny two-layer XOR model with a nonlinear hidden layer and a scalar loss. For a fixed graph, derive the backward operations once and evaluate them with current inputs, weights, and activations on every step. For a dense layer `Y = XW + b` with a shared bias, the incoming gradient `G` gives `dX = GWᵀ`, `dW = XᵀG`, and `db = sum(G, axis=0)`. Keep array operations intact. A wrapped layer can supply an explicit backward rule.

First compare a deterministic rectangular batch against hand-derived gradients and finite differences. Then demonstrate XOR training with the same model. Prototype in one file; extract a reusable layer with the [module trial](phrase-modules.md) before growing a public neural-network library. Use runtime tracing only if an example actually needs data-dependent control flow. No speed or training result has been established for this proposal.

The planning check reproduced the two binary64 examples with separate multiply and add in Python. Mojo numerical behavior, extraction, derivative phrases, and timing remain implementation checks.
