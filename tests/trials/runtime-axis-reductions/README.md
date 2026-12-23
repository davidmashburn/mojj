# Can a reduction take its axis on the left?

The [centering trial](../direct-axis-centering/README.md) used a runtime
axis for `numpy.mean`. This follow-up tests the same choice for 18
reductions with no existing dyad. For example, if the rows are 1, 2 and
3, 8, the sentence

```mojj
1 numpy.mean (2 2 reshape 1.0 2.0 3.0 8.0)
```

gives the two row means 1.5 and 5.5 under the permissive policy.
The strict variant rejects the Boolean literal `1`. The bare verb still
reduces the whole input when it has only one argument. The checked-in
library rejects the two-argument form.

## Run

From the repository root with `patch` available, run

```sh
pixi run --locked python3 -B tests/trials/runtime-axis-reductions/check.py
uv run --no-project --python 3.13 --with numpy==2.5.5 python tests/trials/runtime-axis-reductions/reference.py
```

The first command tests the unmodified library in a temporary directory,
applies the [permissive policy](runtime.patch) there and then layers the
[strict policy](strict.patch) on top. It runs both variants in default
and contraction-disabled modes. Add `--cli` to the first command to run
the same script through each variant's `bin/mojj` with the pinned Mojo
REPL. The second command independently checks scalar
and Boolean axis rules in NumPy. All other comparisons use Mojj's typed
kernels as the oracle. Agreement measures dispatch fidelity, including
kernel limitations.

## Results and boundaries

On macOS arm64 and emulated Linux x86-64 with Mojo 1.1.0, all 18
baseline verbs rejected a left axis. At `0f5ac0e`, both policies matched
542 results and 430 errors in each compiler mode on each host. Of the
972 signed integer axis calls, eight used to fail before `d70de74`.
Boolean `argmin` and `argmax` now accept four valid axes each.

The nine fixtures cover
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
  `0` and `1` as Boolean nouns. The permissive policy treats both as
  integers. All 324 Boolean calls agree with their integer counterparts
  in each mode. This also allows `(numpy.isfinite 2.0)` to select axis 1.
  The strict policy rejects all 324 calls, including literal 0 and 1.
  Both reject a Float64 axis, even 0.0.
* A literal `axis _1` still takes one argument. A second axis fails even
  if it agrees. Descriptions and monadic results stay the same. A vector
  of axes fails directly. Explicit `numpy.mean rank 0 _` applies each axis
  separately and stacks the two equal-shaped results in this example.
* Leave `numpy.average` to its data and weights. Both weighted forms
  remain intact. The scan `numpy.cumsum` and difference `numpy.diff`
  still reject a left axis.

## Which form to use

Keep writing `numpy.mean axis 1 readings` in public phrases. Both trial
policies accept a computed Int such as `(tally 7)` or `(numpy.sum 1)` on
the left, but neither can distinguish the Boolean literal `1` from the
result of a true predicate once it receives the noun. Requiring Int
preserves the NumPy distinction at the cost of a surprising rejection
for a common literal. Allowing Bool can silently select a different axis
as the data changes.

The CLI script compares a computed Int axis with literal `axis 1` on
all 18 verbs, then exercises zero, a negative index, both Boolean
literals, a predicate, a floating-point axis and a repeated axis.
The permissive variant expects 23 equalities and two diagnostics.
The strict variant expects 20 equalities and five diagnostics.
Neither patch changes the installed Python interface. Keeping reduced
dimensions remains a separate decision. Both use `keepdims=False`.
