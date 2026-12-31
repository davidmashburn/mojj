# The missing first item

The [neighbor measures example](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/examples/algorithms/neighbor-measures.mojj)
already has a discrete analogue of an integration constant. Prepend a
chosen first item to the differences and total each nonempty prefix.

```text
modifier betweenNeighbors f is behead f curtail
steps is minus betweenNeighbors
restore is (sum prefix) of append

samples is 1.0 4.0 2.0 6.0
steps samples
(head restore steps) samples
7.0 restore steps samples
```

The differences are `3 −2 4`. Starting at the original head recovers
`1 4 2 6`. Starting at 7 gives `7 10 8 12` with the same differences.

## What an inspector could show

For a forward difference along the leading axis, show the **exact
arithmetic** family of nonempty sequences with given differences d.

```text
x = C restore d
x[0] = C
x[i] = C + sum(d[0:i])
```

Here the slice excludes i. Subtract adjacent equations to recover d.
Conversely each difference fixes the next item once the first is known.
This argument concerns finite sequences and needs no continuous derivative
or integration rule. The inspector must establish the actual
`behead minus curtail` structure and axis before offering this reading.

* C has the trailing shape. For rows `[1,10] [4,8] [2,11]`, starting
  at `[7,4]` gives `[7,4] [10,2] [8,5]`. A scalar 7 extends to `[7,7]`,
  yielding `[7,7] [10,5] [8,8]`. Both work. Scalar starts alone miss
  independent column offsets. For a 2×0 matrix the sole possible first
  row is empty.
* An empty difference list can mean either zero samples or one.
  A singleton round-trips. For an empty vector the filled head produces
  `[0]`, and for 0×2 it produces one zero row. If the original leading
  length is unknown, include the empty source as a separate possibility
  when d is empty.

## Why the evaluation must stay visible

Mojj sums each prefix from the right. With Float64 samples `[1e16,0,1]`
the differences are `[-1e16,1]`. The last total is
`1e16 + (-1e16 + 1) = 0` after rounding. Taking steps again gives
`[-1e16,0]`. With Int samples `[-1,0,Int.MAX]`, both differences fit,
but `1 + Int.MAX` overflows before adding −1.

`((sum of reverse) prefix) of append` recovers both examples by changing
the addition order. Even this version takes `[1e16,1]` to `[1e16,0]`
because subtraction already rounded away the unit. Keep the family as
an explanation. Neither round trip licenses a general optimizer rewrite.

## Replay

Use Python 3.10+ and the existing Mojj Pixi environment from the planning tree.

```sh
python3 research/differences/trial.py ../mojj
```

[The driver](trial.py) reuses the [native harness](../index-maps/native.py)
to extract local revision `a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e`,
expand the example with its prompt, and compile [the probe](probe.mojo)
in a temporary directory. Written and default evaluation passed the cases
above, comparing dtype, shape and values or the expected overflow. These
checks cover selected Int and Float64 vectors and matrices. Higher ranks,
mixed types and nonfinite values were not tested.
