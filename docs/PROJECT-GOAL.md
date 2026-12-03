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
