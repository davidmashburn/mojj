# Checking Mojj transformations with Lean

The polynomial correspondence and rank-two transpose pilots landed. A third trial proves the exact Int64 success domain of one simplification and checks its native correspondence on 39 inputs. [December 11 implementation and remaining work](december-11-implementation.md).


Proposed December 10, 2026 against [main at 81c103d](https://github.com/davidmashburn/mojj/tree/81c103daace6296c3396cdb31ddce101e18ac2a4). Use Lean during development to check transformations whose meaning can be stated independently of their implementation. Keep the proof tools in the trial environment so running a Mojj phrase requires only Mojj. Begin when the [polynomial extraction trial](polynomial-phrases.md) has an expression tree and coefficients to inspect.

## A checked example and its scope

```lean
theorem differenceOfSquares (x : Int) :
    (x + 1) * (x + 1) - x * x = 2 * x + 1 := by
  simp only [Int.add_mul, Int.mul_add, Int.one_mul, Int.mul_one]
  omega
#print axioms differenceOfSquares
```

Lean 4.36.0 checked this example with its core libraries. The axiom report listed `propext` and `Quot.sound`. The theorem covers every mathematical integer. For checked Int64, an intermediate square can overflow even when the simplified result fits. For Float64, rounding at `x = 2⁵³` changes the result. An optimization of ordinary evaluation would need a separate statement covering machine arithmetic and observable failures. [Lean proof checking](https://lean-lang.org/doc/reference/latest/Elaboration-and-Compilation/)

## First experiment: check actual extractor output

1. From one run of Mojj's extractor, save the original recognized scalar tree and the ascending coefficient vector it produced. Export the tree before simplification so errors in coefficient extraction cannot change both sides of the claim.
2. In a test harness, decode the small supported tree vocabulary into an integer evaluator and interpret the vector independently as a polynomial. Ask Lean to check that the two values agree for every integer input. Preserve operand order, literals, and the identity of the variable. Unknown nodes or malformed artifacts fail the check.
3. Accept `(x + 1)² − x²` with `[1, 2]`. Deliberately substitute `[1, 3]` and require the harness to reject it. Include an asymmetric subtraction fixture to catch swapped operands. Check for unfinished proofs and inspect the axioms. Keep existing Mojo tests for recognition, overflow, and diagnostics.
4. Record the source phrase, emitted artifacts, theorem, toolchain, and checker outcome together. A successful check establishes the equation for that exported pair. Confidence in the original phrase still depends on the parser, exporter, and interpretation of the nodes. Review these mappings against Mojj and exercise them with independently specified fixtures.

## Second candidate: rank-two transpose

For a row-major source of shape `[h, w]`, an output coordinate `(r, c)` satisfies `r < w` and `c < h` for natural-number indices. Prove that the gather expression in the trial selects source coordinate `(c, r)` at offset `c * w + r < h * w`. Relate the trial's flat output index and its quotient/remainder split to those coordinates. Prove separately that the result shape is `[w, h]`, including zero extents where an elementwise theorem alone holds vacuously. Compare the model to the runnable trial and keep native checks for representable sizes and empty-array behavior. [Transpose derivation](https://github.com/davidmashburn/mojj/blob/81c103d/docs/PRIMITIVE-BASIS.md) · [Runnable phrase](https://github.com/davidmashburn/mojj/blob/81c103d/tests/trials/primitive-basis/transpose.mojj)

Only the displayed integer theorem was checked during planning. The checker and transpose proof are proposed work.
