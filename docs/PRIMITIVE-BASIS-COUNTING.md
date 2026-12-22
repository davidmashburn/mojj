# Counting rules for the primitive basis

A count of primitives means something only after we fix what a definition may use for free and what it means to match a word. These rules apply to every leaf count in [PRIMITIVE-BASIS.md](PRIMITIVE-BASIS.md) and the [primitive-basis trials](../tests/trials/primitive-basis/README.md).

## Derivations and leaves

A **derivation** is a checked-in Mojj phrase, evaluated by `bin/mojj run`, whose result is compared with a **target**: one public meaning, that is, a word in one valence. Its **leaf set** is the set of distinct billed words and literals the phrase uses, and its **count** is the size of that set. A leaf used several times is billed once. Leaves are meanings, so a word used both monadically and dyadically is billed twice; this matches the per-meaning rows of the [inventory](../tests/trials/primitive-basis/inventory.md). A user-defined word or modifier is billed by expanding its body.

A count is an upper bound for its target under these rules. A minimality claim must also say whether it is inclusion-minimal or minimum cardinality, as the Boolean section of the basis study distinguishes.

## Literals

- A literal inside the derivation is a leaf, billed once per distinct value and dtype. `1` and `1.0` are two leaves.
- A noun given to a modifier, such as the `1` in `sum rank 1`, is a literal leaf.
- Fixture lines are inputs and are not billed. These are the lines that build the sample (`source is 2 3 reshape 1 2 3 4 5 6`) and the witness lines that apply the target (`numpy.transpose source`).
- A literal may be replaced by a phrase that produces it. The phrase's leaves are then billed instead.

## Wiring

Wiring selects, reuses, reorders and composes arguments. It cannot create a value, so it is free:

- name binding with `is`, application, grouping, and splitting a sentence across assignments;
- trains (forks and hooks), `cap`, `of`, and `bind`;
- `left`, `right`, `identity`, and `reflex`.

These are the operations the Boolean lower bounds treat as free. Literals bound with `bind` are still billed under the literal rules.

## Modifiers

Every other adverb and conjunction is a leaf, billed once per phrase and separately from the verb it modifies. `iota times insert outShape` bills `iota`, `times`, and `insert`. The same applies to `rank`, `repeat`, `suffix` and the other non-wiring modifiers in [SYNTAX.md](SYNTAX.md). Insert is billed because [reduction-lower-bound.md](../tests/trials/primitive-basis/reduction-lower-bound.md) shows that finite dyad wiring cannot replace it.

Under these rules the rank-two [transpose.mojj](../tests/trials/primitive-basis/transpose.mojj) has thirteen leaves: `shape`, `reverse`, `tail`, `iota`, `times`, `insert`, `floor`, `divide`, `residue`, `plus`, `ravel`, `reshape`, and `gather`. [fliplr.mojj](../tests/trials/primitive-basis/fliplr.mojj) drops `reverse` and adds `minus` and `1`, giving fourteen. [flipud.mojj](../tests/trials/primitive-basis/flipud.mojj) adds `head`, giving fifteen. [tally.mojj](../tests/trials/primitive-basis/tally.mojj) has four: `head`, `append`, `1`, and `shape`.

## Host operations

Host operations are Mojo or Python code: native sweeps such as [transpose.mojo](../tests/trials/primitive-basis/transpose.mojo), the runners, and typed `mojj` exports that have no phrase word. They are not billed, and they cannot supply any part of a derivation. A native sweep builds its index tensor with host arithmetic. It checks the index formula over more shapes than the phrase covers, but the leaf count belongs only to the checked-in phrase. If the host supplies an index tensor, the derivation computes a different function, moving atoms by given indices, and must be counted as one.

## Equivalence

A derivation matches its target on a stated domain when, for every input in that domain:

1. both succeed or both raise an error;
2. on success, the results agree as dense nouns, with the same dtype, dimensions, and row-major atom bits. A 2-by-0 result differs from a 0-by-2 result, an empty Int64 result differs from an empty Float64 result, and `-0.0` differs from `0.0`. When only NaN payloads differ, the claim must say that equality is up to NaN payload.

Error text is outside this equivalence. A claim of **diagnostic equivalence** also requires the same message. Known mismatches are recorded, such as the integer overflow from monadic `square` naming a different operation than `times reflex`.

Every count names its domain, for example rank two, extents zero through two, and Int64. A count for a whole public word must cover every dtype, empty shapes, and every supported valence. A narrower count describes a fragment of that word.

## Evidence

The `*.mojj` trials print each derived result beside its target's result. `pixi run test-primitive-basis-mojj` fails when a phrase cannot be evaluated, but it does not compare the printed values. Assertions over whole domains come from the native sweeps in `pixi run test-primitive-basis-indexing`, and those sweeps check the host formula rather than the phrase. Each claim should say which kind of evidence supports it.
