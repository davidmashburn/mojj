# Owned axis permutation on Apple M4

The baseline is the row-major J transpose kernel at `b79fc1a`. Both executables
compile the same driver with Mojo 1.1.0 using the default floating-point mode.
The driver calls the public dyadic J transpose expression on Int64 arrays, mutates the input and consumes an element of
each output. Each block executes both builds with the same seed. Their checksums
must match. The order alternates across eight blocks. Process startup and the
warm-up run are outside each timed interval.

| Shape and operation | Median baseline time / candidate time |
| --- | ---: |
| Empty (47, 0, 11), move axes | 1.30× |
| (17, 31), identity | 17.56× |
| (7, 11), reverse axes | 3.16× |
| (127, 127), reverse axes | 15.38× |
| (257, 509), reverse axes | 16.20× |
| (11, 17, 29), order (1, 2, 0) | 14.63× |
| (7, 1, 1, 3, 17), order (1, 3, 2, 0, 4) | 8.25× |

These measurements include copying into an independent, owned output.
Timing coverage is limited to Int64 on this M4. [All 56 pairs](m4.csv)

To repeat, compile `trial.mojo` twice with `pixi run mojo build`, setting `-I`
to each checkout’s `src` directory and `-o` to a distinct executable. Then run
`python3 compare.py BASELINE_BINARY CANDIDATE_BINARY samples.csv`.
