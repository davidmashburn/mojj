# Integer keys: first occurrences, membership and sums

This is the bounded phrase trial for J4 and J5 in
`origin/project-planning:plans/work-packages.md` at `9d6b4c2`.
[keys.mojj](keys.mojj) composes existing verbs. It introduces no native
runtime operation or public grammar.

```mojj
import keys

k is 3 _2 3 7 _2 3
values is 10 20 _4 8 5 1
queries is 7 99 _2 3 99
keys.firstSeen k
keys.duplicates k
keys.unique k
queries keys.member k
k keys.sums values
```

The results, in that order, are:

```text
[True, True, False, True, False, False]
[False, False, True, False, True, True]
[3, -2, 7]
[True, False, True, True, False]
[7, 25, 8]
```

`firstSeen` marks each key's first occurrence; `duplicates` is its
complement. `unique` filters the input with that mask, preserving encounter
order. `queries member k` preserves query order and repeats, returning false
for missing keys. `k sums values` returns one sum per observed key, in the
same order as `unique k`. The two result vectors are the J5 result-shape
contract: an integer key vector and an aligned integer sum vector, each of
length equal to the number of distinct keys. Missing query keys do not add
groups. Nonadjacent occurrences belong to the same group.

Inputs are rank-one Int64 key and query vectors, with an aligned rank-one
Int64 value vector for sums. Sums must fit checked Int64 arithmetic,
including intermediate additions. Empty keys and values produce empty
key, mask and sum vectors. Empty queries produce an empty membership
vector; nonempty queries against empty keys produce all false.

Read `firstSeen` as “no equal key at an earlier position.” `same` is the
pairwise equality table; `earlier` compares each pair of positions. Their
product marks earlier matches. `groups` compares the first-seen keys with
every input key, giving a Boolean matrix of shape `[distinct, input]`.
Its dot product with the values gives the sums. This construction allocates
quadratic tables. It is a small-input semantics and readability experiment;
no performance measurements or optimization claims are made.

Run the normal CLI example and the independent J comparison from the repo root:

```sh
pixi run mojj run tests/trials/integer-keys/example.mojj
pixi run python -B tests/trials/integer-keys/check.py
```

The checker requires the already-installed
[checksum-pinned J runtime](../../reference/README.md). It verifies the
executable and both library digests and J's reported version, without
downloading anything. It reads the actual phrase definitions, expands them
with the CLI's existing verb expander, and compiles them through `Expr`.
Builds and oracle scripts use a temporary directory that is removed on exit.
`--output /path/to/results.json` retains full typed oracle results when needed.

The integer cases include empty/singleton/all-equal/all-distinct vectors,
nonadjacent repeats, repeated and missing queries, empty queries, exact
neighboring integers beyond `2^53`, both Int64 endpoints, endpoint values
and cancellation, plus all key vectors of length zero through four over
`[-1, 0, 2]`. Values, ranks, axis lengths and storage dtypes are checked
exactly, with J's `~:`, `~.`, `e.` and `+//.` as independent references.
Four mismatched key/value lengths must raise in both runtimes, including
one empty argument. Error categories and messages are not compared.

## Why the contract stops at integer keys

The installed J 9.6.3 oracle uses comparison tolerance `2^-44`. Consider the
Float64 triple

```text
a = 1
b = 1.0000000000000426
c = 1.0000000000000853
```

At that tolerance, `a = b` and `b = c`, while `a = c` is false. The checker
examines all six permutations and compares pairwise equality, membership,
first-seen masks, unique keys, representative-to-input equality rows and keyed sums.
For float keys those rows can overlap. J assigns each input to one group
when computing keyed sums with `+//.`. For integer keys the rows partition
the input. It also checks
J's exact comparison variant `~:!.0`, which marks all three as distinct.
Membership queries include nearby values absent from the input: default
`e.` accepts them, whereas `e.!.0` rejects them.

For `[a, b, c]`, pinned J's `~:` is `[1, 0, 1]`, and its unique keys are
`[a, c]`. The trial's mask is `[1, 0, 0]`: it rejects `c` because the earlier
`b` compares equal, even though `b` was itself rejected. With values
`[10, 20, 30]`, J's keyed sums are `[30, 30]`; the trial returns `[30]`.
These are required counterexamples, not accepted float-key behavior.
The composed phrases do not enforce the input boundary with type guards.

Confidence is high that this construction cannot be generalized to
tolerance-based keys: the live oracle and phrase disagree on these inputs.
J-compatible representative selection and group assignment with additional
oracle coverage would be needed to support float keys. This trial chooses no
general equality or hashing strategy. Float value sums, overflow/promotion,
NaNs, infinities, mixed types, higher-rank keys, heterogeneous groups and
oblique diagonals remain outside its contract.

## Observed verification

On 2026-12-10, the compiled checker passed on macOS arm64 with Mojo 1.1.0
(`8189361e`), `--fp-mode contract=off`, and the installed checksum-verified
J 9.6.3 runtime from `tests/reference/runtime.json`. The initial run used
`a080f06` with concurrent edits outside the trial. After review, the checker
pinned the six sum outcomes from each runtime and the identities of all 12
differences. The revised checker passed in the shared feature checkout.

```text
133 integer cases / 931 values, shapes and dtypes agree with pinned J
4 mismatched key/value lengths rejected by both runtimes
6 tolerance-sensitive Float64 permutations: 12 deliberate differences; integer-only contract retained
```

The normal CLI run of [example.mojj](example.mojj) also exited zero and
matched all ten expected output sentences: the five results above, empty
mask and unique vectors, five false memberships against empty keys, an
empty-query membership vector, and an empty grouped-sum vector.

This is bounded conformance evidence, not an exhaustive proof for all Int64
inputs. No reader study, performance benchmark, Linux run, or general float
key verification was performed. The full `test`, `demo` and `package-smoke`
tasks were skipped because this trial changes no core code.
