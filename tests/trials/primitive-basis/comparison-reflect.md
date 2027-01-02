# Dyadic comparisons by reflection

The [phrase census](phrase-ledger/outputs/ledger.md) retains `LESS/D`,
`GREATER/D`, `LESS_EQUAL/D`, and `GREATER_EQUAL/D`. The direct trial
uses two acyclic recipes under the [counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md).

| Target and spellings | Dyadic recipe | Billed leaf |
| --- | --- | --- |
| `GREATER/D` (`>`, `greater`, `gt`) | `less reflex` | `LESS/D` |
| `GREATER_EQUAL/D` (`>:`, `greater_equal`, `ge`) | `less_equal reflex` | `LESS_EQUAL/D` |

The union is two already-retained leaves. Free dyadic reflex swaps arguments.
No constants, rank controls, counterpart monads, or target dyads occur in
either body. Keep each public Kind and its aliases, including `<:`,
`less_equal` and `le` for the retained inclusive comparator.
`>` and `<` have unsupported monads. `>:` and `<:` keep their respective
increment and decrement monads, including checked integer overflow,
Float64 behavior and empty result dtypes.

The [executable reference bodies](phrase-ledger/outputs/reference-bodies.md)
go one step further. `less_equal` tests `less or equal`. Both tests
fail on unordered inputs, while flipping the result of `equal` gives
`unequal` even for NaNs. Applying that last test to the same argument
twice yields `numpy.isnan`. Binding zero to equality gives
`numpy.logical_not`. The trial compares two ways to recognize ordered numbers.
The test `(less bind _) or (0 bind less)` accepts every number, including
positive infinity, which passes only the second test. The alternative
`(less bind _) or (__ bind less)` uses both infinities and agrees on NaNs,
signed zeros and the tolerance boundary. Both can select native equality.

## Direct-call proof and limits

The domain is well-formed dense Bool, Int and Float64 nouns and the ordinary
success or shape-error outcomes of a direct dyadic call. [AtomicKernel](../../../src/mojj/_atomic.mojo)
uses rank zero on both sides. [Prefix agreement](../../../src/mojj/nouns.mojo)
tests matching dimensions on the common prefix and uses the longer shape,
including for zero atoms. The rank-zero metadata remains rank zero under
[Reflex](../../../src/mojj/modifiers.mojo). Reversing the arguments
preserves admission, output shape, and the pair of atoms read at each output
index. Every result, including an empty, has Bool dtype.

The [comparison kernel](../../../src/mojj/predicates.mojo) compares exact
integers when both atoms are Bool or Int. Otherwise it converts both to
Float64, so mixed inputs can lose integer precision. Its relative tolerance
test is symmetric, using the strict rounded bound
`min(abs(a), abs(b)) > (1 - 2^-44) * max(abs(a), abs(b))` after exact equality
and the sign, infinity and NaN gates. Swapping operands exchanges less and
greater, preserves equal, and preserves unordered. Both ordering dyads in
each pair return false for unordered, even the inclusive pair. These facts
give the same Bool atom bits after reflection. They also cover signed zeros,
infinities, subnormals and Float64 values at a tolerance boundary.

## Contextual counterexamples

- A vector of length 2 compared to a vector of length 3 fails both ways.
  The public verbs report `vector lengths 2 and 3 differ`. The reflected
  phrases report `vector lengths 3 and 2 differ`.
- On an empty Int vector, `greater insert` yields Bool false and
  `greater_equal insert` yields Bool true. Both reflected operands fail
  with `Insert identity is unsupported for this verb`. A zero-row matrix
  exposes the same metadata requirement. A nonempty right fold and
  representative explicit rank calls, including empty frames, agree.
- `reflex` introduces a monad that compares its argument with itself.
  Both English comparisons reject a single argument. For `>:`, the
  reflected phrase would replace increment with a Bool result. It also adds a parsed node and
  depth. Deep expressions using a primitive can be admitted where the
  inline phrase is rejected. `Expr.describe` and the CLI explanation
  JSON distinguish the public names from the reflected structures.
- [Optimizer lowering](../../../src/mojj/_optimizer.mojo) leaves these
  comparison and reflex nodes alone. The [vector regions](../../../src/mojj/_vector_region.mojo)
  and [Expr dispatch](../../../src/mojj/strings.mojo) expose no special
  Float64 comparison path for this rewrite.
- Scalar symbolic AD supports `increment` and `decrement` with derivative one.
  It rejects these comparison dyad forms under binding or reflex.
  [ArrayGrad](../../../src/mojj/autodiff.mojo) evaluates both dyadic forms
  in the forward pass and has no reverse rule for either. The
  [prepared runtime](../../../python/phrase_runtime.mojo) and its
  [named array emitter](../../../python/array_runtime.mojo) reject all four
  dyadic sentences before serializing bytecode. The prepared scalar
  `INCREMENT` and `DECREMENT` instructions still execute the named monads
  in differentiated compositions.

The direct scalar kernel also reads its arguments in call order. Passing
two nonscalar inputs to that entry point distinguishes the first failing
accessor. The typed replay checks both orders and a raw unknown dtype for
each public comparator. Swapping operands before reading them can change
the first error even if the numeric result on valid scalars agrees.

## Conditional shared bill

The trial-local `ReflectedArm` keeps the original atomic agreement order,
description, monadic behavior and insertion identity, then invokes the
retained comparator on the swapped **atoms**. No execution reaches the
original dyadic predicate. This models substituting the dyadic body behind
the existing registry and metadata. The typed adapter supplies evidence
about that boundary under the ledger's conditional named-delegation
convention. The checked-in phrases supply the leaf counts.

The snapshot below uses the checked-in ledger at `3470d06` on the feature
checkout based on `b476752`. For a later ledger retaining these same four
dyads, the conditional change is still one leaf per delegation.

| Population | Recorded at `3470d06` | Either named delegation | Both |
| --- | ---: | ---: | ---: |
| Baseline | 205 | 204 | 203 |
| Retained before recipe literals | 197 | 196 | 195 |
| Expanded recipes and adapters | 200 | 199 | 198 |

Both monadic leaves stay in every column. The two retained dyadic leaves
are already included, so the conditional change adds zero leaves.
The whole-context inline candidates fail on insertion, regardless of the
ledger's exclusion of diagnostic text from its value-equivalence rule.
The conditional figures assume named atomic-body delegation with all
public behavior above preserved. The checked-in census still retains both
targets.

## Reproduce

The original six reflection blocks compare 14 displays. The typed
replay crossed 56 nouns in both argument positions and observed 2,836
exact successes and 300 matching rejection cases per pair. It also checked
the asymmetric error text, empty insertion, rank, AD and prepared controls.

Run from the repository root with the pinned Mojo 1.1.0 environment.

```sh
DERIVED_CHECK=1 pixi run --locked test-primitive-basis-mojj tests/trials/primitive-basis/comparison-reflect.mojj
pixi run --locked mojo run --fp-mode contract=off -I src -I python tests/trials/primitive-basis/comparison-reflect.mojo
pixi run --locked mojj explain 'x > y'
pixi run --locked mojj explain 'x (less reflex) y'
pixi run --locked mojj explain 'x >: y'
pixi run --locked mojj explain 'x (less_equal reflex) y'
```

To reproduce the four compile-time reverse-mode rejections, run this in Bash
from the repository root. Each compile must fail with
`no array gradient rule for dyad`.

```bash
probe_dir=$(mktemp -d)
trap 'rm -rf "$probe_dir"' EXIT
for op in 'greater' '(less reflex)' 'greater_equal' '(less_equal reflex)'; do
    printf 'from mojj import ArrayGrad, Bindings\n\ndef main() raises:\n    _ = ArrayGrad["x %s y"].gradient(Bindings())\n' "$op" > "$probe_dir/probe.mojo"
    if pixi run --locked mojo run -I src "$probe_dir/probe.mojo" > "$probe_dir/probe.log" 2>&1; then
        exit 1
    fi
    rg -m 1 'no array gradient rule for dyad' "$probe_dir/probe.log" || exit 1
done
```

The replay targets canonical dense nouns on the pinned macOS arm64 build.
Malformed typed storage, allocation failure, FP exception flags, cross-platform
execution, and an installed Python wheel build are outside the evidence.
