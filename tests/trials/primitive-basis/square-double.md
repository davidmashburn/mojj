# Square and double by valence

Each phrase below matches a direct call over well-formed dense Bool, Int64
and Float64 nouns, including scalars and arbitrary shapes. Success means the
same dtype, rank, dimensions and atom bits. Both calls must raise on bad
inputs. The counting rules treat error text and modifier behavior separately.
[Counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md)

| Target | Phrase | Billed leaves | Context limitation |
| --- | --- | --- | --- |
| `square` monad | `times reflex` | dyadic `times` (1) | Whole-noun rank. Integer overflow names multiplication. |
| `double` monad | `plus reflex` | dyadic `plus` (1) | Whole-noun rank. Integer overflow names addition. |
| `square` dyad (NAND) | `complement of and` | monadic `complement`, dyadic `and` (2) | Whole-noun ranks. Empty insertion error text differs. |
| `double` dyad (NOR) | `complement of or` | monadic `complement`, dyadic `or` (2) | Whole-noun ranks. Empty insertion error text differs. |

The four direct definitions use five distinct leaves in total. `reflex` and
`of` supply free wiring. All five leaves are retained in the illustrative
ledger candidate, and there is no dependency on either valence of `square`
or `double`. `or` uses the private `_nand` function, whose body expands to
scalar `_not` and `_and` on validated bits. That private expansion introduces
no dependency on the public `square` dyad.
[Phrase ledger](phrase-ledger/README.md) · [Boolean kernel](../../../src/mojj/predicates.mojo)

## Arithmetic monads

Reflex calls the dyad with the same noun in both slots, so prefix agreement
pairs each atom with itself. The native monads and arithmetic dyads both
use `_numeric_int` to promote Bool to Int64, then `_checked_mul` or
`_checked_add` in the same row-major order. They succeed and overflow at
the same atoms. Both return Int64 for empty Bool and Int64 nouns, Float64
for empty Float64 nouns, and preserve the full shape. Float64 uses the
same ordinary multiply or add on two identical operands in either path.
The native Float64 double also applies that add in four-wide SIMD lanes.
The replay compares the raw bits, including the sign of zero and NaN
payloads, across scalar, array, SIMD and tail paths on the pinned toolchain.
[Reflex](../../../src/mojj/modifiers.mojo) · [Arithmetic](../../../src/mojj/verbs.mojo)

`shape atop square` on `1 0` returns shape `[2, 0]`, one empty shape per
scalar. `shape atop (times reflex)` returns the vector `[2]`. Wrapping each
reflex in `bind plus` restores atomic monad rank. Verb–verb `bind` calls
the same monadic implementation as `atop` and inherits the rank of
monadic `plus`, the atomic identity. On empty frames the arithmetic body's
zero prototype succeeds and has the required result dtype. The current
ledger bills two leaves per bond phrase, the original dyadic arithmetic
and monadic `plus`. Their union has three leaves. Writing the same computation
with `atop plus` adds the billed monadic `atop` leaf to the union. A count
that bills these equivalent uses of rank lifting consistently must account
for the rank behavior of verb–verb `bind` as well.
[Verb binding](../../../src/mojj/modifiers.mojo) · [Rank lifting](../../../src/mojj/array_modifiers.mojo) · [Counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md)

The typed `ArrayGrad` API has a reverse rule for the native `square` AST
and rejects a reflex monad in its place. Its supported repeated-argument
sentence `x times x` also differs in the pullback. For `x = 1.0e308` and
seed `0.25`, `square x` returns a gradient of positive infinity since its
rule doubles `x` before multiplying by the seed. Each repeated-input
multiply contributes `2.5e307`, producing a finite gradient of `5.0e307`.
[Array reverse rules](../../../src/mojj/autodiff.mojo)

## Boolean dyads

The target and inner predicate in each phrase use the same atomic dyad
lifting and `boolean_value` conversion. They check the same prefix shape
agreement and validate exactly the paired atoms in the same order. That
conversion accepts Bool, exact Int64 `0` and `1`, both Float64 zeros, and
Float64 values within the open tolerance interval around `1.0`. It rejects
NaNs, infinities and other values. Empty output has no pairs to validate
and is Bool with the agreed shape. `complement` negates each Bool after
validation, which is exactly the NAND/NOR truth function and preserves
the result shape and dtype. Shape and admission errors have identical text.
[Atomic lifting](../../../src/mojj/_atomic.mojo) · [Boolean conversion](../../../src/mojj/predicates.mojo)

With `x = 1 0` and `y = 1 0`, `x (shape atop square) y` and
`x (shape atop double) y` give shape `[2, 0]`. Substitution of either
`complement of …` phrase gives `[2]` because `of` reports whole-noun
ranks. Native empty insertion and insertion over the `of` phrases both
raise, with verb-specific and generic diagnostics respectively.
[Composition](../../../src/mojj/verbs.mojo) · [Insertion identities](../../../src/mojj/predicates.mojo)

Atom-rank `atop` and explicit `rank 0` have a shared obstruction. Native
`3 square 0.0` and `3 double 0.0` reject the invalid `3`. With an empty
Float64 vector for the right argument, they return an empty Bool vector.
`rank_dyad` at two atomic ranks calls its body on `(3, 0.0)` for the actual
scalar pair and uses the same pair as the prototype on the empty frame.
One cell body cannot raise for the scalar call and succeed for the
prototype. This rules out the class of repairs that use that rank lifting
directly at two atomic ranks. Contextual elimination stays open.
[Rank lifting](../../../src/mojj/array_modifiers.mojo)

## Reproduction

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/square-double.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/square-double.mojo
```

The typed replay checked 2,106 successful square inputs and 16 overflow
inputs per monad phrase, plus 2,114 double successes and 8 overflows per
phrase. Each dyad had 1,040 exact successes and 1,076 matching errors
across the same 2,116 ordered pairs. Fixtures include integer boundaries,
signed zeros, subnormals, infinities, signed quiet and signaling NaNs,
1,024 deterministic Float64 bit patterns, mismatched and prefix-extended
shapes, and empty shapes with very large extents. The replay compares bits
on the pinned Mojo 1.1.0 arm64 macOS toolchain. Linux NaN behavior, resource
exhaustion and exhaustive modifier substitution were outside this replay.
[Phrase examples](square-double.mojj) · [Typed replay](square-double.mojo)
