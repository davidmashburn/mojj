# Bounded NumPy oracle replay

The root replay records NumPy **2.5.5** results for the Float64 pilot:
`numpy.add`, `numpy.subtract`, `numpy.multiply`, `numpy.divide`, first `numpy.diff`,
and `numpy.sum`. It contains 62 value cases,
11 inputs NumPy rejects, and one composed literal expression. Results are
checked through Mojj's public `Expr` API, including the packaged library.
The replay also checks its own assertions. Equal element values with the wrong
dtype, rank, or extents must each trigger the corresponding failure.

The [installed Python tests](../../python/tests/test_api.py) also check
caller-owned storage at the prepared vector ABI. A square computed into a
detached copy passes the value check on that copy and fails the check on
the original buffer. Writing directly to the original passes both checks.
The public array pipeline still returns newly allocated results.

The [pilot contract matrix](pilot-contracts.md) distinguishes typed Mojo,
compiled phrases and prepared Python calls for add, diff and sum.

## Replay offline

From the repository root, with the pinned Pixi toolchain installed:

```sh
pixi run test-numpy
pixi run package
pixi run package-numpy-smoke
```

`tests/numpy/run_replays.py` discovers every `tests/numpy/*/replay.mojo` plus the
root arithmetic replay. Signal replay is excluded and covered by `pixi run
test-signal`. List the corpus without executing:

```sh
python3 tests/numpy/run_replays.py --mojj-root src --list-only
```

The runner compiles `predicates/replay.mojo` and
`predicate_reductions/replay.mojo` separately to limit compiler memory use.
When running either file directly, include `-I tests/numpy` for the shared
Boolean checks.

`replay.mojo` and `_checks.mojo` use Mojo and Mojj only. The runner uses the Python standard library. The Mojo fixtures run offline. The `-I build`
invocation resolves Mojj from the built package rather than `src`.

## Regenerate or check the oracle

NumPy is a development-only oracle. The generator refuses any version other
than the exact pin in `requirements-oracle.txt`.

```sh
uv run --python 3.13 --with numpy==2.5.5 python tests/numpy/generate.py
uv run --python 3.13 --with numpy==2.5.5 python tests/numpy/generate.py --check
```

An existing environment with that version can run the script directly.

`fixtures.json` contains logical input shapes, exact binary64 input and output
bits, expected dtype, error categories, and per-result numerical bounds.
`replay.mojo` is generated from the same records. `--check` compares both files
byte for byte and performs no writes. `--output-dir` can regenerate into a
separate directory for comparison. No timestamp or platform path is embedded
in either generated file.

## Coverage and numerical policy

Cases cover scalar and trailing-axis broadcasting, rank-3 arrays, positive and
negative axes, empty and singleton dimensions, and logical values from
transposed or reversed NumPy views. Those views are serialized in C logical
order and become owned contiguous Mojj nouns; this does not test arbitrary
Mojo strides or zero-copy view interoperability.

Every successful result checks the exact Float64 dtype, rank, shape, and atom
count. Broadcast arithmetic and diff compare finite result bits exactly, including signed zero
and subnormals. Infinities compare sign and value. NaNs compare classification;
their payload and sign are deliberately unspecified.

Finite sums permit an absolute error of
`4 * gamma_n * sum(abs(x)) + 2 * n * min_subnormal`, with
`gamma_n = n * eps / (1 - n * eps)` and binary64 `eps = 2**-52`.
The bound covers rounding in both NumPy's and Mojj's addition orders without
requiring identical reduction trees. It is intentionally loose for severe
cancellation. Empty, scalar, singleton, and all-zero sums have zero bounds;
when both answers are zero their signs must match. The corpus uses finite
magnitudes for this bound and checks NaN or infinity results separately.

The pipeline checks actual intermediate values after broadcasting and after
differences, then checks the final `[23.0, 25.0]`. The same operations also run
as one literal sentence, with an exact description assertion:

```text
numpy.sum axis 1 numpy.diff axis 1 (2 3 reshape 1.0 2.0 4.0 3.0 5.0 8.0) numpy.add 10.0 20.0 30.0
```

Rejection cases require the corresponding Mojj error category, checked by a
message fragment, for incompatible broadcast shapes, out-of-range axes, and
scalar diff. Exact error text is not compared to NumPy's Python-specific
messages. Other dtypes, optional NumPy arguments,
random/exhaustive testing, NaN payloads, performance, and other toolchains or
platforms are outside this corpus.

## Integral sums and products

On Bool inputs, `numpy.sum` counts true atoms and `numpy.prod` returns one
when every atom is true, including empty lanes. The [integral replay](int_accumulation/replay.mojo)
checks the same rules for scans and NaN-skipping reductions. All return
Int64 and wrap modulo 2⁶⁴. The [kernel checks](../test_numpy_kernels.mojo)
cover extrema, invalid storage, empty lanes, the composed absolute value
path and typed `keepdims`. The [holdout](int_accumulation/holdout.py)
compares scans, differences, sums and products against NumPy 2.5.5 for 900 seeded
arrays and all shapes of rank zero through four with extents zero through
three. Each structured shape checks the default axis, both spellings of
every axis and, for nonscalars, the two adjacent out-of-range axes. Both settings of
`keepdims` are tested for sum, product, nansum and nanprod on both
Int64 values and negative-value masks.
The same masks test `numpy.diff` against both NumPy and adjacent inequality.
Each mode covers 153,274 results, including 48,486 expected errors.

```sh
pixi run --locked mojo build -I src tests/numpy/int_accumulation/differential.mojo -o build/integer-default
pixi run --locked mojo build --fp-mode contract=off -I src tests/numpy/int_accumulation/differential.mojo -o build/integer-off
uv run --no-project --python 3.13 --with numpy==2.5.5 python tests/numpy/int_accumulation/holdout.py build/integer-default build/integer-off
```

## Bool × Int64 arithmetic

[`bool_int_multiply/replay.mojo`](bool_int_multiply/replay.mojo) pins
`numpy.add`, `numpy.subtract` and `numpy.multiply` on Bool × Int64 in both
argument orders to NumPy 2.5.5.
Every successful mixed case checks exact Int64 dtype, rank, dimensions, atom count
and values through both the typed function and compiled `Expr`. Cases cover
both signed endpoints under true and false masks, integers above Float64's
exact range, scalar/vector and matrix broadcasting, alternating higher-rank
axes, singleton and empty shapes, and incompatible dimensions even under
zero masks or empty axes. NumPy views are materialized in logical C order.
The exact-sales trial supplies the billable sales/credit caller.

The generator checks both NumPy operand orders and independently verifies
mixed results with Python integers. Nine Bool pairs also check addition
against logical OR, multiplication against logical AND and rejection of
subtraction. Bool × Float64 and Int64 × Float64 remain dtype errors in
Mojj, including empty inputs. Handwritten controls
check malformed Bool/Int64 storage, result ownership, literal binding and
composition. `int_add/replay.mojo` retains like-typed wrapping arithmetic and
checks bound Bool offsets in both subtraction orders. Python prepared data bindings
retain their Float64 domain; computed Bool/Int64 operands use the shared
arithmetic kernels without a new binding or ABI.

The mask is read in its original storage. The [allocation probe](../perf/mixed_allocations.mojo)
compares equal-length inputs at 4,096 and 1,048,576 atoms in both argument
orders. For all three operations on the M4, aligned allocation bytes grew
by eight bytes per additional result in both floating-point modes. This
measures the aligned allocator only and makes no timing claim.

```sh
uv run --python 3.13 --with numpy==2.5.5 python tests/numpy/bool_int_multiply/generate.py --check
pixi run mojo run --fp-mode contract=off -I src tests/numpy/bool_int_multiply/replay.mojo
pixi run python3 tests/perf/probe_allocations.py tests/perf/mixed_allocations.mojo
pixi run mojo run --fp-mode contract=off -I src tests/numpy/int_add/replay.mojo
pixi run mojo run -I src tests/trials/exact-sales/check.mojo
```

Omit `--check` to regenerate the multiply replay. It is discovered by the
existing source and package replay tasks and needs no NumPy at replay time.
