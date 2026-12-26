# The phrase is the program

These three lines estimate the area under a curve sampled at unit intervals. You can read them aloud, run them, and change the calculation.

```console
mojj> neighbors =: behead plus curtail
mojj> area =: sum of halve of neighbors
mojj> area 1.0 4.0 9.0
9.0
```

Read the second line aloud as “area is the sum of half the neighbor sums.” To unpack the first line, drop the first sample to get `4 9`, drop the last to get `1 4`, then add the lists element by element. That makes `5 13`. Half of each sum gives the area of a trapezoid one unit wide. The two areas, 2.5 and 6.5, add up to 9.

Now change one word in the calculation. Define `rises =: behead minus curtail` and use the same three samples. The two lists still line up, but subtracting their entries gives the successive rises, `3.0 5.0`.

Naming `neighbors` made it a word you could use in `area`. The first test of Mojj is whether you can do that for an algorithm of your own and hand it to someone who can explain and change it. Even a reader new to J can ask an agent to unpack the words and check that reading on three samples. The short definition is what you keep. Some algorithms still need a new primitive written in Mojo.

The second test is speed. The compiler recognizes the pattern in `area` and reads neighboring samples as it sums. The same rule works for `sum of abs of (behead minus curtail)`, the total distance traveled by a sequence that can change direction. On one Apple M4 with 8,192 Float64 samples, the compiled area phrase took about 5.3 microseconds and total variation about 5.8 microseconds. Both met the target of taking at most 10% longer than a hand-written Mojo loop with the same arithmetic and grouping. The challenge is to get that result for the next algorithm someone writes. [Examples, measurements and limits](../tests/perf/phrase-extensibility/README.md)

[Try naming your own verbs](CLI.md) or [compare longer algorithms side by side](ALGORITHMS.md).

## Build the vocabulary from primitives

Mojj aims for a minimal basis of array operations and ways to combine them. A reader should be able to start at a public word, expand its definition one step at a time, and see which primitives supply its behavior. The current implementation already does this for part of the vocabulary. The goal is for every word outside the basis to have an executable definition in terms of simpler words. Choose the definition a reader can most readily explain, then prefer the shorter of equally clear definitions. Judge the compiler’s execution strategy separately. A complete basis for Mojj is still open. The [first basis study](PRIMITIVE-BASIS.md) derives Boolean logic from integer order and proves what changes when only Boolean gates are available. Its [trial corpus](PRIMITIVE-BASIS.md#trial-corpus) links the [inventory census](../tests/trials/primitive-basis/README.md#inventory-census) and runnable gather derivations (rank-3 transpose, `rot90` composition, 1-D `reverse`).

Take the mean of four readings. Run `bin/mojj explain --definition mean` to see `mean is sum divide #`. For one input, `#` counts the items. On `1.0 2.0 3.0 4.0`, the two branches of the fork give 10 and 4, so the result is 2.5. Open `sum` the same way and you get `plus insert`, which adds the readings from the right. Writing `sum divide tally` gives the same average here. The built-in definition keeps `#` because it also has a two-input meaning. [Parser expansion](../src/mojj/_syntax.mojo) · [Definition checks](../tests/test_derived_definitions.mojo)

When adding a word, publish its defining phrase if the existing vocabulary can express it. Check that the expansion preserves the supported one- and two-argument meanings, ranks, shapes, numeric behavior and errors. When a primitive is needed, document the missing operation and an input that reveals the gap. A compiler can give a common phrase a fast implementation while keeping the expansion as its definition and correctness reference.

## Writing a whole algorithm

Start a runnable example with Mojj words such as `divide`, `bind`, and `gather`. For an iterative algorithm, include how the state starts, how one step changes it, and how the program reaches its result. The [dense Adam example](../examples/algorithms/adam.mojj) names its step `adam is move of remember`. Read it from the input outward: update the optimizer's memory, then move the weights using that updated memory. A fixed training run reads `(adam repeat 100) initial`.

When a phrase is hard to explain, look at the data it builds. Adam starts with a row of weights, two powers initialized to one, and two moments initialized to zero. Each of the last four rows is constant and as wide as the weights. That observation gives the initializer its shape:

```text
constantRows is (left rank 0) table
powersAndMoments is 1 1 0 0 constantRows w
initial is w append powersAndMoments
```

With three weights, predict five rows of width three. With two weights, the same four constants describe rows of width two. A name like `constantRows` earns its place by telling the reader how the shape changes on the next input.

When helping someone revise a phrase, show the runnable expression early. Carry the reader's choices into each revision. For Adam, the two moments can share an equation inside the step while the caller still reads `adam repeat 100`. If the reader asks why a line is awkward, draw its result on a tiny input and try another way to build it. A suggestion to append five rows tells you which shape the reader wants. Verify how `append` handles vectors, then look for the clearest way to produce that shape.

Check the initialized state and every state row against a reference after one step and several steps. Name the entry point you ran. A verb applied through Mojo's `Expr` API and a complete prompt sentence can hit different compiler limits, as the [Adam regression trial](../tests/trials/adam-gradient/README.md) shows. A speed comparison needs its own measurement.
