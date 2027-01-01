# A spring in Poem

Run the [example](../examples/stats/spring.mojj) and its [compiled checks](../tests/test_spring.mojo) from the repository root.

```sh
bin/mojj run examples/stats/spring.mojj
pixi run test-spring
```

The CLI imports `stats.mojj` from the example's directory. Compiling each
sentence in the REPL can take several minutes. The checks use compiled
Poem expressions directly and compare the centered dot-product fit with
`mojj.stats.paired_moments`.

## Move one mass

The state holds position followed by velocity. With unit mass and unit
stiffness, acceleration is `force is minus`. The verb `dt` multiplies its
argument by 0.1. A half kick changes velocity, a full drift moves the
mass, and a second half kick uses the new position. This is velocity
Verlet. Starting at rest at 1 gives the following results.

| Steps | Position | Velocity |
| ---: | ---: | ---: |
| 1 | 0.995 | −0.09975 |
| 10 | 0.5399512509335086 | −0.8406435124348495 |

At time 1 the Euclidean error against `(cos(1), −sin(1))` fell from
0.00089886 to 0.00022455 when the step halved to 0.05. Ten steps of
−0.1 from the ten-step result recovered both initial entries within
1e−12. Over 1,000 forward steps of 0.1, the largest absolute relative
energy error was 0.002500 to six decimal places. For this initial state,
energy divided by initial energy is the state dotted with itself.

## Connect three masses

For three unit masses, positions are displacements from equilibrium.
`laminate` keeps position and velocity in separate rows of shape
`[2, 3]`. Appending the vectors would produce six entries in one row.
`behead minus curtail` gives the two neighbor extensions. Subtract the
extensions padded at the left from those padded at the right to give
each spring equal and opposite forces with no external load. The initial
displacements `[1, 0, 0]` produce forces `[−1, 1, 0]`.

The script binds the state after the drift to `halfway` because expanding
both chain kicks into one verb exceeds the expression size limit.
The test checks shape at each kick and drift for 100 steps. Net force
and total momentum stay within 1e−12 of zero, and the sum of positions
stays within 1e−12 of one.

## Estimate the spring law

`laminate initial` starts a one-row history. Each application of
`identity append (step of tail)` advances just the last state and
appends the result. Zero repetitions keep the initial row. Ten yield
an 11 × 2 history ending at the ordinary ten-step result. This short
experiment copies a growing array, so total copying is quadratic.
`prefix` applies a verb independently to each prefix and would require
replaying the steps to get each endpoint.

For positions q and interval h, pair each interior q[i] with
`(q[i+1] − 2q[i] + q[i−1]) / h²`. The eleven positions give nine pairs.
The fitted slope estimates −k/m, so recovering stiffness requires a
known mass. The example gives slope −0.9999999999999896 and intercept
−8.9e−15. Verlet itself satisfies that difference equation. This fit
checks the alignment and the arithmetic. The independent trajectory
check above measures accuracy.

Sampling cosine directly gives a predicted slope of
`−4 sin²(h/2) / h²`. At intervals 0.1 and 0.05 the measured slopes were
−0.99916694 and −0.99979168. Halving the interval cut the bias by about
four. These samples are noiseless. Differencing independent position
errors of standard deviation σ gives acceleration noise of standard
deviation `sqrt(6) σ / h²`, which grows fourfold when the interval halves.
