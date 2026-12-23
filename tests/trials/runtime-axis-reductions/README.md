# Can a reduction take its axis on the left?

The [centering trial](../direct-axis-centering/README.md) used a runtime
axis for `numpy.mean`. This follow-up tests the same choice for 18
reductions with no existing dyad. For example, if the rows are 1, 2 and
3, 8, the sentence

```mojj
1 numpy.mean (2 2 reshape 1.0 2.0 3.0 8.0)
```

gives the two row means 1.5 and 5.5 in the trial. The bare verb still
reduces the whole input when it has only one argument. The checked-in
library rejects the two-argument form.

## Run

From the repository root with `patch` available, run

```sh
pixi run --locked python3 -B tests/trials/runtime-axis-reductions/check.py
uv run --no-project --python 3.13 --with numpy==2.5.5 python tests/trials/runtime-axis-reductions/reference.py
```

The first command tests the unmodified library in a temporary directory,
applies [a two-file patch](runtime.patch) there and reruns in default
and contraction-disabled modes. The second independently checks scalar
and Boolean axis rules in NumPy. All other comparisons use Mojj's typed
kernels as the oracle. Agreement measures dispatch fidelity, including
kernel limitations.

## Results and boundaries

On macOS arm64 and emulated Linux x86-64 with Mojo 1.1.0, all 18
baseline verbs rejected a left axis. In each patched mode the nine fixtures gave 502 matching results
and 470 matching errors across 972 signed integer axis calls. They cover
rank zero through three, empty frames and cells, a 129-element lane,
competing NaN payloads, signed zero, cancellation, an integer above
2^53 and Boolean data. The checks compare shape, dtype, complete Float64
bits, exact error text and unchanged inputs. They also exercise both
extreme machine integers, six invalid axis nouns and malformed storage
for every verb.

* On scalar Float64 input, `numpy.mean`, `numpy.var` and `numpy.std`
  reject axes 0 and −1. The other 15 accept both, consistent with the
  pinned NumPy probe.
* NumPy rejects a Boolean axis on all 18. Mojj parses the literals
  `0` and `1` as Boolean nouns. The trial permits both scalar values,
  including computed Booleans, so the two most common axes work in
  ordinary sentences. All 324 Boolean calls agreed with the corresponding
  integer calls in each mode. A Float64 axis, even 0.0, is rejected.
* A literal `axis _1` still takes one argument. A second axis fails even
  if it agrees. Descriptions and monadic results stay the same. A vector
  of axes fails directly. Explicit `numpy.mean rank 0 _` applies each axis
  separately and stacks the two equal-shaped results in this example.
* Leave `numpy.average` to its data and weights. Both weighted forms
  remain intact. The scan `numpy.cumsum` and difference `numpy.diff`
  still reject a left axis.

The trial supports a per-verb choice. Reserving the left argument for
axes across the library would preclude other binary meanings. A public
change would also need agreement on computed Booleans and coverage
through the interpreter and installed bindings. Keeping reduced
dimensions is a separate decision. The patch always uses `keepdims=False`.
