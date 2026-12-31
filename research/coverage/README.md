# What can the inspector explain in the primitive-basis trials?

The [notation prototype](../notation/) printed both views for **4 of 439**
distinct candidate verb bodies. Keeping Mojj operation names and showing
how arguments flow through them exposed structure in **315 of 439**.
Of those, 271 actually nest calls. These are counts of displayable
structures. They say nothing about how often users find them helpful.
The [text replay](REPLAY.md) checks grouping and runs seven examples.
[Showing where rank applies](rank/README.md) adds 38 diagrams with multiple calls
for a total of 353. [Try the combined inspector](COMBINED.md) on an
example or supply a verb of your own.

```text
(0 bind gather) of (1 bind take)   «gather»({0}, «take»({1}, X))
numpy.minimum bind _0.0            «numpy.minimum»(X, {_0.0})
times reflex                       «times»(X, X)
iota of (minimum insert) of shape  «iota»(«insert[minimum]»(«shape»(X)))
```

`X` may be an array. Braces quote a literal token. Each call keeps Mojj
semantics, including shape rules, nonfinite inputs and checked arithmetic.
The diagram makes no claim about evaluation order or skipped checks.

| Named calls on 439 distinct bodies | Nested | One call with fixed or repeated argument | Opaque root only | Declined |
| --- | ---: | ---: | ---: | ---: |
| Keep the original scalar integer restriction | 140 | 27 | 11 | 261 |
| Keep literal spellings, including vectors | 241 | 44 | 12 | 142 |
| Also name a reduction whose verb is one token | 271 | 44 | 12 | 112 |

Start with token-preserving calls for composition, forks, hooks, reflex and
binding. Exclude opaque roots such as `«numpy.flip axis 0»(X)` from the
useful count. Add `insert` next. It was the first obstacle in 50 cases and
unblocked 30. Rank stopped 48 in the middle row. The fallback declines
unknown structures and missing token links, with 256 visits and 4 KiB per
display. It emits text only.

## Denominator and controls

All 105 committed `tests/trials/primitive-basis/*.mojj` files yield 2,959
single-line `name is RHS` assignments and three separate modifier declarations.
The archived prompt's helpers expand earlier verbs per file and attach used
modifiers. A native session parse classifies each result. Every noun reference
had an earlier binding. No speculative alias lookup or noun evaluation occurs.
There are 1,346 distinct trimmed RHS strings and 1,349 distinct expanded inputs,
including declaration prefixes.

| Native classification | Occurrences | Distinct expanded strings |
| --- | ---: | ---: |
| Noun | 2,474 | 905 |
| Verb blocked by the one-argument role check | 5 | 5 |
| Verb passing that check | 480 | 439 |

The original printer handled sine, cosine, `plus bind 1` and `1 bind times`
(six occurrences). First failures were real literals (155), vectors (34)
and unsupported operations (246). No assignment candidate uses
`derivative`. Separately, removing the final bound `source` from all 24
derivative calls gave 14 printable pairs, 9 of 16 distinct expanded
prefixes. The original outputs round-tripped as 21 distinct Moxi documents
across both samples.

**Keep type and role information.** At input 3 the expanded derivative of
`increment` and the constant `1:` print the same `1` but return Float64 and
Bool respectively. `sign` gives 1 and `times` gives 3 despite a shared node
kind. `plus bind 1` prints `x + 1` and raises overflow at the largest signed
64-bit integer. These native controls do not verify all rendered expressions.

## Reproduce

Run `python3 research/coverage/trial.py ../mojj ../moxi` from the planning
checkout with the existing Pixi environment. It reuses the notation driver
with Mojj `a65aa6b5` and Moxi `f8d02152`, adding classification, token links
and native controls in a temporary copy. Batches hold at most 32 phrases.
The corpus is a fixed test collection. No full session replay, UI rendering
or broader workload estimate was attempted.
