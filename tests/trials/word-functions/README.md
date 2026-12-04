# Building verbs from verbs

In [twice.mojj](twice.mojj), one definition gives a name to a pattern of composition.

```text
modifier twice f is f of f
quarter is halve twice
```

Read the first line as “twice takes a verb and composes it with itself.” The second line derives exactly `halve of halve`. A second use of the same modifier gives `(halve of halve) of (halve of halve)`.

The experimental reader runs before the ordinary Mojj compiler. It accepts curried word definitions, partial application, postfix modifiers and `of`. Defining a word may refer to its parameters and earlier words. Using a native verb as an operand preserves its spelling. Mojj evaluates the resulting phrase on the array.

From the repository root, run the first example with:

```sh
d=tests/trials/word-functions
python3 "$d/derive.py" "$d/twice.mojj" quarter --apply '8.0 20.0' | bin/mojj run -
```

## Recursion during phrase construction

[fix.mojj](fix.mojj) uses the same reader to build a verb from a list of verbs. The empty list gives `identity`. For a nonempty list, compose the first verb with the verb derived from the rest. The list is supplied when building the phrase, so the array compiler receives an ordinary composition.

```text
join recur first rest is first of (recur rest)
assemble recur words is words identity (join recur)

recipe is prepend increment (prepend square empty)
transform is fix assemble recipe
```

Here `words` takes two arguments. An empty list selects the first (`identity`). A nonempty list passes its head and tail to the second (`join recur`). The parameter `recur` lets `assemble` ask for the result on the tail. The fixed-point combinator `fix` supplies that parameter. Neither the reader nor `assemble` has a built-in list traversal.

The file defines two versions of the fixed-point combinator. The eager version delays self-application until it receives the next input. Classical Y expands eagerly until the trial stops it, even for a builder that ignores recursion. With deferred argument evaluation (`--lazy`), classical Y derives the same finite phrase.

```sh
python3 "$d/derive.py" "$d/fix.mojj" transform
python3 "$d/derive.py" "$d/fix.mojj" classical --lazy
python3 -B "$d/test_derive.py" -v
```

Both commands emit `increment of (square of identity)`. On `2 3`, Mojj returns `[5, 10]`. Reversing the two verbs gives `[9, 16]`.

This trial exercises recursion over words known before array execution. Data-dependent recursion would need a representation that survives into the compiled program. The normal prompt accepts the emitted sentences. The recursive definitions in `fix.mojj` require `derive.py`. The [native neighbor measures example](../../../examples/algorithms/neighbor-measures.mojj) uses the one-verb modifier syntax directly.

[A second trial](FOLLOWUP.md) uses one modifier in two array poems, compares two ways to express adaptive integration, and measures how nested modifiers affect compilation and execution.
