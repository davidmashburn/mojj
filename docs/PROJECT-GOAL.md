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

The second test is speed. For Float64 vectors, Mojj already recognizes `behead minus curtail` and reads adjacent samples directly. For `area`, a compiler could likewise compute each panel as the sum needs it, saving intermediate arrays. The goal is for the compiler to choose an efficient plan that preserves the phrase’s numerical behavior. Whether this phrase comes close to hand-tuned speed is open. To find out, check its results against a tuned loop and time both on the same inputs and hardware. [Current phrase optimizations](COMPATIBILITY.md#compiled-phrase-optimization)

[Try naming your own verbs](CLI.md) or [compare longer algorithms side by side](ALGORITHMS.md).
