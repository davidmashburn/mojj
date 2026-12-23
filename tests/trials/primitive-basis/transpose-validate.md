# Two storage checks for packed transpose

The [staged phrases](transpose-validate.mojj) change only the first step
of packed transpose. Both compute the shape after inspecting the source.
The [parser audit](transpose-validate-check.py) counts 17 distinct leaves
for each, up from 16 for the unguarded phrase.

| Source shape phrase | Added leaf | Cost and limits |
| --- | --- | --- |
| `(numpy.take bind (shape 0)) right shape` | Dyadic `numpy.take` | The empty selection avoids copying source atoms. It rejects rank 65 and some valid huge empty shapes. |
| `shape of numpy.real` | Monadic `numpy.real` | Copies all source atoms, including those in Bool and Int64 nouns. Handles the rank and empty controls that take rejects. |

The [typed trial](transpose-validate.mojo) checks both guards against
monadic transpose on malformed ranks, dimensions, dtype and storage.
The copying guard uses the same validation as transpose. On Float64
it checks the Float64 buffer. On every other dtype it calls
`_validate_owned`, which also rejects unknown dtypes. The trial checks
all three dtypes on scalars, rank 65 and huge empty shapes.
`numpy.positive` also handles Int64 and Float64, but rejects Bool.

Two limits survive either change. Session lookup can discard stray
storage before a phrase sees the noun. And dyadic transpose validates
the source before the axes, accepting a tested matrix control that both
guards reject. The monadic storage check cannot stand in for that
ordered pair of checks.

Run from the repository root.

```sh
python3 -B tests/trials/primitive-basis/transpose-validate-check.py
pixi run --locked mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-validate.mojo
DERIVED_CHECK=1 pixi run --locked test-primitive-basis-mojj tests/trials/primitive-basis/transpose-validate.mojj
```
