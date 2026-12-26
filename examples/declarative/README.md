# Build variance from nine definitions

Read [measures.mojj](measures.mojj) one line at a time. Every name stands
for a verb, so the input can stay out of the definitions.

```mojj
total is plus insert
average is total divide tally
squared is times reflex
doubled is plus reflex
```

`insert` puts addition between the readings. The fork `total divide tally`
sends the same readings to both sides and divides the two answers.
`reflex` supplies the input to both sides of a single verb.

```mojj
energy is total of squared
rootMeanSquare is root of average of squared
centered is identity minus average
centeredEnergy is energy of centered
populationVariance is centeredEnergy divide tally
```

Read `of` from right to left. To get the centered energy, first subtract
the average from every reading. Then square those differences and add them.
Dividing by the number of readings gives the population variance.

To see how Mojj can run the root mean square calculation, start
`bin/mojj --source-root examples/declarative` from the repository root and enter

```mojj
import measures
:explain --definition measures.rootMeanSquare
```

```text
measures.rootMeanSquare is root of average of squared
  bound as root of ((plus insert) divide tally) of (times reflex)
```

The first line keeps the helper names you wrote. The bound line shows what
they meant when the verb was defined. Try `:explain --definition measures.average`
to see how the average is built. Here `total divide tally` takes one input.
The [built-in `mean`](../../docs/CLI.md#read-a-named-verb) uses `sum divide #`
so it can also take two inputs.

Then enter `:explain --folds measures.rootMeanSquare`. For a Float64 vector,
the reported loop squares each reading, adds from right to left, divides by
the length, then applies `root`. If the total is NaN, Mojj replays
the written calculation. The inspector shows these rules without evaluating
any data. The [compatibility notes](../../docs/COMPATIBILITY.md#mapped-sums-and-means)
connect these implementations to native comparison tests and a Lean model.
The model proves traversal equivalence for pure, total maps with matching
rounded operations. It leaves out parsing, loop selection and code generation.

Run [readings.mojj](readings.mojj) from the repository root.

```sh
bin/mojj run examples/declarative/readings.mojj
```

For `1.0 2.0 3.0`, the nine definitions give

```text
6.0
2.0
[1.0, 4.0, 9.0]
[2.0, 4.0, 6.0]
14.0
2.160246899469287
[-1.0, 0.0, 1.0]
2.0
0.6666666666666666
```

The last two calls shift every reading by 98. The centered values stay
the same, so the example prints `2.0` and `0.6666666666666666` again.

These definitions use ordinary floating-point arithmetic. An empty vector
has total zero and average NaN. On a matrix, `plus insert` adds rows with
right grouping. See [the typed Mojo example](../rms.mojo) for another
way to express root mean square.
