# One meaning for a phrase in Python and Mojo

**Accepted for implementation, 22 December 2026.** Inspected the clean
`feat/predictable-arguments` tree at `bd457da`. This follows
[predictable arguments](predictable-arguments.md).

## Contract

Whenever Python and compiled Mojo accept a phrase on the same logical inputs,
they must agree on the result or the evaluation error. Compare result rank,
shape, values, ordering and signed zero. Check exceptional Float64 values
without converting through decimal strings. Preserve NaN payloads where the
operation promises bit preservation. Respect the documented Python conversion
of Mojj nouns to Python scalars, lists or NumPy arrays.

The two interfaces admit different inputs and phrases. Keep those boundaries
explicit. A Python-only input validation error or an unsupported spelling
cannot serve as a passing value comparison.

## Why check two paths?

Python prepares instructions from the shared parser. Compiled Mojo specializes
the expression directly. A new instruction for sign initially collided with
the marker for named-array programs. A test of the arithmetic kernel alone
would miss that mistake. The existing installed-wheel check covers 22 phrases
on six vectors. It uses printed floats and omits the new argument roles.

## Implementation and acceptance

1. Extend the independent compiled Mojo reference and compare it with the
   installed Python wheel. Keep existing cases. Include unary times, sign,
   glyphs, reductions, hooks, forks, compositions and scalar derivatives.
   Check empty and singleton inputs, cancellation, signed zeros, infinities,
   NaNs, failures and successful reuse after errors.
2. Reconcile the qualified word inventory with the shared prepared and compiled
   surface. Exercise each shared scientific word on compatible inputs, with
   representative shapes, axes, exceptional values and errors. Detect missing
   or duplicate cases when the vocabulary changes. Identify any exclusions.
3. Repair disagreements at their source. Keep the compiled reference separate
   from the prepared interpreter. Exercise a deliberately changed expectation
   to demonstrate that the comparison detects divergence.
4. Run the isolated wheel checks with and without NumPy and SciPy. Document
   the invariant, command, actual coverage and limits beside the code. Run
   the core checks if production Mojo changes. Report any interrupted runs.

There are infinitely many compositions and input bit patterns. The invariant
applies to all of them. The regression suite gives finite evidence and should
grow whenever a new shared word or counterexample appears.
