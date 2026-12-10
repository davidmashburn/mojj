# Modules for Mojj vocabularies (“mojjules”)

Open idea, recorded 2026-11-30. The motivating example comes from the local
NumPy pilot on top of `main` at `4dfb41d`. The pilot was uncommitted at the
time of writing.

For a matrix with rows `[1, 2, 4]` and `[3, 5, 8]`, Mojj’s `sum A` gives
the column totals `[4, 7, 12]`. The pilot’s `numpy_sum A` gives the scalar
`23`. Both are useful. The earlier spelling `numpy.sum` suggested a call
into Python even though Mojj executes the operation itself.

Would named vocabularies make a program mixing core Mojj, NumPy and SciPy
easier to read? One possible spelling is `use numpy sum as total`, followed
by `total A`. A reader can see where `total` comes from, but has to find its
declaration to understand the phrase. The existing `numpy_sum A` fits on one
line and carries that information at the call site.

## Outcome and open questions

The [two-file module trial](../plans/phrase-modules.md) answers the authored-library question. A caller imports a sibling file and selects its local words by exact dotted name. The XOR example uses one dense layer for both hidden and output activations.

The [scientific vocabulary proposal](../plans/qualified-library-words.md) still has a separate question to test. Can a qualified built-in resolve to the same operation and retain a useful description outside its source context? See the [NumPy and SciPy roadmap](../plans/numpy-scipy.md) for coverage.
