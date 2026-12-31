# What does a row of verbs mean?

Research, December 31, 2026. The design question is whether Poem needs
another way to write a list, another way to assemble array results, or
both. The [symbolic phrase plan](../plans/symbolic-phrases.md) also asks
how these results should look when printed as mathematics.

**Recommendation.** Keep numeric strands. Show the three joins
alongside their results. Compare [checked collect](collect/README.md)
with explicit trains in reader trials. Defer Python-style lists
and first-class collections of verbs. Confidence is high in the examples
below and moderate in the teaching recommendation. Readers who make fewer
shape or grouping errors with another form would change that judgment.

## Start with one input

For `2 3 4`, the same two computations can produce any of these results.
The cells show the rows of the result, in order.

| Verb | Result | Shape |
| --- | --- | --- |
| `identity append square` | `2 3 4 4 9 16` | 6 |
| `identity laminate square` | `2 3 4`<br>`4 9 16` | 2×3 |
| `identity stitch square` | `2 4`<br>`3 9`<br>`4 16` | 3×2 |

When the input is a 2×3 matrix, stitch joins corresponding rows to give
2×6. It does **not** generally put the chosen operation on the last axis.
The [assembly trial](assembly/README.md) checks 119 results including
three empty integer shapes and an empty Boolean vector. An inspector can
print `stitch(x, x^2)` and show a concrete shape when it knows one.
[The math printer](notation/README.md) keeps each of these joins visible.

For three results of equal shape and type, read `(f laminate g) append h` as “make two
layers and add a third”. For more results, work from the right.

```text
(minimum insert) append sum append (maximum insert) laminate (sum of square)
```

On that same vector the four statistics are `2 9 4 29`. A matrix yields a
row per statistic. The [four-statistic trial](fanout/README.md) compares
five runnable spellings including a custom modifier, plus a mockup with
an explicit introducer. For the repeated simple arms, the flat train accepts
16 applied arms and the balanced train 21. Balancing the tree trades
nesting depth for a different grouping. With unequal shapes, the same
four calculations on the same scalar produced three atoms in one grouping
and six in the other. Do not silently rebalance arbitrary forks.

### Where does rank apply?

On the original vector, `(right laminate square) rank 0` produces three
pairs. `(right rank 0) laminate (square rank 0)` produces two triples.
The [rank trial](coverage/rank/README.md) verifies both. Even deleting
the parentheses around the fork yields a [valid phrase](coverage/rank/REPLAY.md)
that changes the shape. Keep the scope visible in the output.

### What would a strict join add?

Consider two empty arrays of shapes 2×0 and 0×2. Ordinary laminate
makes a 2×2×2 block of zeros. The [shape guards](shape-guards/README.md)
reject this before assembly. The short test is `match bind shape`.
Getting a helpful failure takes extra work. Comparing two empty
arrays whose axes encode rank and shape yields the disagreeing lengths,
but the diagnostic counts rank as the first axis.

Both guards correctly classified 169 ordered shape pairs. Both also let
9007199254740993 lose a unit when paired with 0.5. The [collect prototype](collect/README.md)
checks the type as well as the shape. On `2 3 4`, changing the last arm
of `right collect square collect increment` to `behead` reports
`collect arm 3: axis 0 expected 3, got 2`. The explicit train pads the
row with zero. Grouping adjacent collections preserves row order, though
right-nested groups exhaust the prototype's parser space sooner.

## The best case for brackets

A nested literal shows row boundaries at the point of entry. In
`2 3 reshape 1 2 3 4 5 6` you have to recover the rows by counting.
A rectangular spelling can catch a short row before reshape fills it.
That benefit is worth testing with hand-entered matrices. It gives little
reason to replace `1 2 3`, or to make verbs into array elements.

The [compatibility probe](brackets/README.md) found no square brackets
in 147 tracked `.mojj` files. Yet `[1, 2, 3] 9` gives `[1, 2, 9]`,
`[square, double] 3` gives `[36]` and `[]` is a verb. These meanings
would change. Trying the old parser first makes a literal depend on what
follows it. The explicit `;[` experiment avoids these examples and
lowers six small rectangular literals to existing words. The marker is
an experiment. Its punctuation has no demonstrated readability advantage.

The [literal census](brackets/demand.md) found ten exact matrices in
the examples, eight distinct. Consider the watershed footprint.

```text
3 3 reshape 0 1 0  1 0 1  0 1 0
0 1 0 , (1 0 1 ,: 0 1 0)
;[[0,1,0],[1,0,1],[0,1,0]]
```

Delete the middle zero from the second row. Reshape cycles the data,
the join pads on the right, and the introduced literal rejects the row.
Delete a **whole row**, though, and the literal accepts a 2×3 matrix.
A shape requirement belongs to the consumer even with a checked literal.

**A shorter alternative uses Poem strands.** Compare the last line with
`;[0 1 0; 1 0 1; 0 1 0]`. The [row trial](brackets/rows/README.md) kept
the original numbers in all ten matrices, including decimal weights.
Against terse `$` reshapes the average saving was one character. The
potential benefit is error detection. Dropping a separator silently turned
a 2×3 matrix into 1×6. Nested rows caught that mistake. Requiring at least
two rows would also catch it, at a cost of leaving two examples to reshape.
Test those two spellings against ordinary Poem before reserving a marker.
The adapters disagree on `;[7]` and represent competing designs.

## Four design choices that can vary independently

| Question | Example | Consequence |
| --- | --- | --- |
| How are values collected? | `1 2 3` | A dense vector already has a literal spelling. |
| What receives the argument? | `cos` and `sin` | Both see the same input in a fork. A collection of callable values could also be indexed or rearranged. |
| Where do results go? | Two coordinate vectors or a sequence of points | Adding a leading axis and operating separately on each angle produce different shapes. |
| What happens when the parts differ? | An input and its tail | Filling, extending scalars and rejecting unequal shapes give different answers. |

### Selecting a verb before calling it

There is a case where even perfect assembly loses information. The
[selection experiment](selection/README.md) uses the same input 3
and asks for two different things from the same three verbs.

| Selected verbs | Apply each to 3 | Apply the fork to 3 |
| --- | --- | ---: |
| `square right square` | 9 3 9 | 9 |
| `square plus square` | 9 3 9 | 18 |

The three answers cannot tell us whether to add the squares. The
middle verb has a different role in the two questions. Keeping numeric
IDs into a fixed menu preserves enough information for this example.
Revisit collections of verbs if programs routinely build such menus
and rearrange them for several consumers.

A more immediate use case is selecting one operation without calling
another that would fail. A gather of already computed answers cannot
do that. A two-way conditional can. Test it first on a program with a
stopping condition and an invalid next step.

[BQN’s Choose](https://mlochbaum.github.io/BQN/doc/choose.html) computes
an index from the arguments, picks one function and passes it the same
arguments. A Boolean chooser puts the false case at index zero.
[J’s Agenda](https://www.jsoftware.com/help/dictionary/d621.htm) can go
further and select a whole train. Either choice creates new questions.
Is the selector a scalar for the whole input or an array of decisions?
What if the selected branch returns a shorter vector? Can one show both
alternatives in a diagram without suggesting that both ran?

### Other precedents

* [J's Tie](https://www.jsoftware.com/help/dictionary/d610.htm) builds a
  noun representing verbs. [Evoke Gerund](https://www.jsoftware.com/help/dictionary/d612.htm)
  chooses an operation on it. The [worked examples](https://www.jsoftware.com/help/learning/14.htm)
  also show selection and reshaping. Mojj's [vocabulary plan](../plans/j-vocabulary.md)
  deferred general gerunds. Reconsider them if a program needs to select,
  permute or reuse the same verbs with several ways of combining their
  answers. A fixed rotation matrix alone needs none of that machinery.
* [Factor’s cleave combinators](https://docs.factorcode.org/content/article-cleave-combinators.html)
  give the same input to two, three or a sequence of computations. Each
  computation can leave results on the stack. In Mojj a dense array
  still needs an axis, a common type and a policy for unequal shapes.
* [BQN's array notation and display](https://mlochbaum.github.io/BQN/doc/arrayrepr.html)
  distinguish formatting an array for a reader from generating source
  that constructs it. A matrix on the screen need not settle the language's
  bracket syntax.
* [NumPy stack](https://numpy.org/doc/stable/reference/generated/numpy.stack.html)
  requires equal shapes and selects a new axis. This is a useful test
  contract even if Poem never accepts a Python list.
* [MathML's parallel representations](https://www.w3.org/TR/MathML3/chapter5.html)
  provide a precedent for keeping a mathematical rendering associated with
  its source. The useful idea for Poem is the association. An XML dependency
  would be unnecessary for a terminal printer.

## What evidence would earn a language change?

1. Compare shapes, dtypes, ordered values and failures on the same inputs.
   Empty axes, mixed types and a shorter branch should distinguish choices
   that a scalar demonstration hides.
2. Try the same task with ordinary words, a user-defined modifier and a
   proposed form. Include the cost of helpers and inspect the expanded
   parser tree. A new spelling may compress the source without removing
   a runtime check.
3. Treat the existing [primitive accounting rules](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/docs/PRIMITIVE-BASIS-COUNTING.md)
   as the baseline. Routing an input to several branches is wiring.
   Building a new array or checking an otherwise unchecked shape costs
   operations. Give the expansion and its domain before counting it.
4. Keep human readability open until readers can predict unseen examples.
   Character counts, a successful parse and agreement between agents are
   all insufficient for that judgment.

## A reader test that could change the decision

Start with the [two printable forms](reader/README.md) to isolate the
effect of adding a view while keeping the source fixed. They cover
rank, composition and differentiation. The following tasks test a
different question. Does changing the source spelling itself help?

Give two matched groups of readers the same examples and equal practice.
Alternate which spelling appears first. Use fresh inputs for the scored
tasks so remembering an answer cannot substitute for reading the phrase.

* Enter a 2×3 matrix, a one-item vector and a matrix with one short row.
  Compare a rectangular literal with an explicit shape and flat data.
  Record missed short rows, accidental scalar results and corrections.
* Predict the shape and row order of two summaries over a vector, then
  a non-square matrix. Ask what a shorter third arm and an empty input
  will do. First compare an ordinary fork with a row of verbs defined
  to expand to that exact fork, including padding and promotion. Give each
  form the same result-axis contract. In a second comparison keep the
  spelling fixed and teach one group the permissive rules and the other
  strict rules. This separates recognition of the spelling from discovering
  a shape mistake.
* Read a second integral. Identify which choices remain after one
  endpoint difference and after specifying value and slope at a point.
  Compare the [numeric initial data](anchoring/README.md) with a formula
  containing two named parameters.

Score each prediction against the contract for that spelling. Report
wrong answers and their reasons separately from time and preference.
If literal entry improves while verb assembly does not, pursue only the
literal. If the gain comes from catching mismatches, prototype a checked
join first. No human results have been collected.
