# A storage check for packed transpose

The [staged phrase](transpose-validate.mojj) uses
`(numpy.take bind (shape 0)) right shape` to compute the source shape.
The left arm asks for an empty selection. It makes the kernel inspect the
source before the fork returns the right arm's shape. The [parser
audit](transpose-validate-check.py) counts 17 distinct leaves, up from 16
for packed transpose. Only dyadic `numpy.take` is new.

The [typed trial](transpose-validate.mojo) matches native transpose errors
for malformed ranks, dimensions and storage passed directly to the guard.
It also shows why the guard cannot replace the native validation.

- Take rejects rank 65 and some huge empty arrays whose transpose is valid.
  The copying identity `numpy.positive` handles the tested Float64 cases
  but gives no general dtype-preserving guard.
- Looking up a stored noun can discard stray storage before the guard sees it.
- Dyadic transpose checks its source before the axes. It also accepts a
  tested matrix control that the guard rejects.

Run from the repository root.

```sh
python3 -B tests/trials/primitive-basis/transpose-validate-check.py
pixi run --locked mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-validate.mojo
DERIVED_CHECK=1 pixi run --locked test-primitive-basis-mojj tests/trials/primitive-basis/transpose-validate.mojj
```
