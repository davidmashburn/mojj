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

## Open questions

- Where would an import apply in a CLI session or a packaged `Expr`? What
  should happen when a vocabulary exports an existing word such as `sum`?
- Could aliases resolve to the same verb before optimization? What should
  `describe()` show to someone reading a phrase outside its import scope?
- Is selecting built-in vocabulary enough? What real program would benefit
  from defining a verb in one Mojj file and exporting it to another?

A useful next discussion would start with one mixed-vocabulary program written
both ways. The import spelling, scope rules, and user-defined modules are open.
See the [NumPy and SciPy roadmap](../plans/numpy-scipy.md) for the array pilot.
