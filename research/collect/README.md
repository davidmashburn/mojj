# One leading axis for a row of verbs

Try reading this as “keep the input, its square and its successor.”

```text
(right collect square collect increment) 2 3 4

2  3   4
4  9  16
3  4   5
```

Each verb receives the same argument or pair of arguments. If all results
have shape S and the same element type, the answer has one leading axis
of length equal to the number of verbs, followed by S. A scalar per verb
gives a vector. A vector per verb gives a matrix. The result is itself
computed by a verb, so `(right collect square) rank 0` on the same input
gives three pairs.

The useful difference shows up when a calculation changes.

```text
((right laminate square) append behead) 2 3 4
(right collect square collect behead) 2 3 4
```

The first produces a final row of `3 4 0`. The second reports
`collect arm 3: axis 0 expected 3, got 2`. Arms count from one and axes
from zero. The trial also requires equal element types. Otherwise joining
the integer 9007199254740993 with 0.5 can lose a unit during conversion.

## How the experiment works

The [patch](collect.patch) makes `collect` a conjunction, a modifier
between two verbs. An authored postfix modifier takes just one verb.
The parser turns adjacent collections into one chain of ordinary forks.
The first checked join calls laminate. Each subsequent join checks the
next result against the shape after the leading axis and calls append.
No verb list exists at runtime.

```text
f collect g collect h
(f collect g) collect h
f collect (g collect h)
```

All three spellings give the same rows when they fit. A first attempt
treated a parenthesized pair as one arm. That made the second spelling
fail even on three equal vectors. Now the parser flattens only adjacent
collections. An intervening operation such as rank keeps its own meaning.
Use explicit laminate to stack two completed matrices into a cube.

**Recommendation.** Keep the checked interpretation for reader trials.
The ordinary version hides where filling can happen. The checked version
gives readers a prediction they can test, including on empty arrays.
Confidence is moderate until readers try modifying and grouping longer
phrases alongside the [existing spellings](../fanout/README.md).

Two costs matter before adoption. Rebuilding a right-hand collection
leaves old nodes in the parser's fixed arena. With repeated `right` applied
to 3, a flat chain fits 16 arms while a fully right-nested chain fits
seven. The eighth hits the 64-node limit. A production design should
lower the whole chain once. Also, `collect` takes a previously available
session name. No tracked `.mojj` file at the pinned revision used that
word. Private prompt bindings remain unknown.

## Replay

Run from the research checkout with a Mojj checkout containing
`b10ad79758a3a8ef7c6ed7e4b42bfe2f834b1b93` and its installed Pixi
environment. The runner patches a temporary archive of that revision.
It uses Mojo 1.1.0 (8189361e), Bash, Git, tar and Python 3.

```sh
research/collect/run.sh ../mojj
research/collect/run.sh ../mojj '(right collect square collect increment) 2 3 4'
research/collect/run.sh ../mojj '(right collect (square collect behead)) 2 3 4'
research/collect/run.sh ../mojj --ordinary '(right collect square collect behead) 2 3 4'
```

The third command intentionally fails. The fourth disables the checks in
the temporary compiler for comparison. This switch belongs to the runner.
Extra arguments are closed, single-line ASCII noun sentences compiled
against an empty session. Prompt bindings, modules and the explanation UI
are outside this experiment.

With no sentence the [native trial](trial.mojo) checks parser limits,
invalid operands, optimized and written evaluation, shapes including
zero extents, element types, dyadic application, a four-statistic report,
modifier substitution, grouping, rank and diagnostics. It compares the
three-arm result with the explicit train on six integer inputs.
