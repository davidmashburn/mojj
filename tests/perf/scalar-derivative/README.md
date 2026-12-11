# Reusing a scalar derivative

The slope of `square of sin` at `x` is `2 sin(x) cos(x)`. This benchmark
compares the derived Mojj verb, the same formula written as a Mojj verb, and
the formula written directly in Mojo. A separate installed-wheel benchmark
measures the cost of preparing the derivative once and calling it from Python.

## Compiled Mojo

All three arms consume the same cyclic sequence of 257 Float64 inputs from
−1.5 through 2.5. Before timing, each arm checks every input against
`sin(2*x)` within an absolute tolerance of 2e-15. Timed batches keep the
result and accumulate it in order. The program rotates the starting arm
across nine rounds of 131,072 calls per arm. Both phrase arms use
`Expr.apply`, including scalar noun construction and result conversion.

| Native evaluation | Median ns/call | Observed range |
| --- | ---: | ---: |
| `(square of sin) derivative` | 140.82 | 132.21–146.50 |
| `((2&*) of sin) times cos` | 141.36 | 135.37–155.34 |
| `(2.0 * sin(x)) * cos(x)` in Mojo | 5.90 | 5.84–7.10 |

The two Mojj arms have overlapping timings. This trial resolves no extra
per-call cost attributable to deriving this slope. The plain Mojo control
is about 24 times faster than either phrase here. Its direct scalar
arithmetic bypasses the noun interface. No allocation or instruction
profile was collected to isolate the source of the difference.
[Raw native observations](native.csv)

The parser allocated six syntax nodes for the original verb and thirteen
each for the derived and hand-authored slopes. This counts the entire
parser arena, including intermediate nodes. Building the single executable
containing all arms took 10.71 s with existing compiler caches on this host.
The build measurement includes the Pixi invocation, compilation and linking.
A separate paired run built one executable per slope with the same driver,
compiler options and scratch paths. Each binary then checked a runtime-supplied
argument outside the build timer. Across four pairs with alternating order,
the derived phrase took a median 7.75 s (6.74–8.90 s) and the authored phrase
6.58 s (6.37–6.68 s). Both built with existing compiler caches under concurrent
host load. These wall times include Pixi startup and linking. They cannot
isolate the time the compiler spent on differentiation.
[Paired build observations](setup-build.csv)

## Installed Python

Each batch makes 2,048 calls. The benchmark rotates the order of the three
evaluation arms across nine rounds. A separate preparation batch precedes
each round and includes disposal of the temporary callables. Correctness
checks precede the batches and each evaluation batch checks its checksum.

| Operation | Median ns/call | Observed range |
| --- | ---: | ---: |
| Call a prepared derivative | 2,921 | 2,823–3,004 |
| Prepare and call on every input | 10,572 | 10,325–11,181 |
| Prepare and discard | 7,377 | 7,194–10,535 |
| Evaluate the hand formula in Python with `math.sin` and `math.cos` | 78 | 76–79 |

In a single fresh interpreter after importing Mojj, the first preparation took
453 µs and its first call took 131 µs. Import and interpreter startup are
excluded. Reuse saved about 7.7 µs per subsequent evaluation on this host.
The Python entry point still converts each input, calls the native library
and converts the result. [Raw Python observations](prepared.csv)

## Matched preparation costs

The installed scalar binder accepts `(square of sin) derivative` directly.
It rejects the authored slope `((2&*) of sin) times cos` at byte 10.
For the paired preparation comparison, both sources therefore multiply the
slope by `identity derivative`, whose value is one. This selects the scalar
binder for both sources and gives both the same extra operation.

Across six alternating pairs of 2,048 preparations per arm, the derived
source took a median 14.68 µs per preparation (13.72–19.16 µs) and the
authored source took 16.58 µs (16.21–17.04 µs). These times include parsing,
lowering, construction and immediate disposal of the callable. Each batch
first checked the resulting slope at 257 points outside the timer. The
measurements compare these two complete source texts. Their different lengths
and syntax trees also contribute to preparation cost.
[Paired preparation observations](setup-prepare.csv)

## Reproduction

From the checkout root, use the pinned Pixi environment and a temporary
directory. Building the wheel from a Git archive keeps setuptools output out of
the checkout. The isolated interpreter imports from the wheel installation.

```sh
(
  set -eu
  tmpdir=$(mktemp -d)
  trap 'rm -rf "$tmpdir"' EXIT
  mkdir "$tmpdir/source"
  git archive HEAD | tar -x -C "$tmpdir/source"
  time pixi run --frozen mojo build --fp-mode contract=off -I src \
    tests/perf/scalar-derivative/native.mojo -o "$tmpdir/native"
  "$tmpdir/native" 131072 9
  python3 tests/perf/scalar-derivative/compare_setup.py build --pairs 4
  py=$(pixi run --frozen python3 -c 'import sys; print(sys.executable)')
  pixi run --frozen uv build --wheel --python "$py" \
    --out-dir "$tmpdir/wheels" "$tmpdir/source/python"
  uv pip install --python "$py" --target "$tmpdir/site" "$tmpdir"/wheels/*.whl
  pixi run --frozen python3 -I -S -c \
    'import sys,runpy; sys.path.insert(0,sys.argv.pop(1)); sys.argv.pop(0); runpy.run_path(sys.argv[0],run_name="__main__")' \
    "$tmpdir/site" tests/perf/scalar-derivative/prepared.py --calls 2048 --rounds 9
  pixi run --frozen python3 -I -S -c \
    'import sys,runpy; sys.path.insert(0,sys.argv.pop(1)); sys.argv.pop(0); runpy.run_path(sys.argv[0],run_name="__main__")' \
    "$tmpdir/site" tests/perf/scalar-derivative/compare_setup.py prepare --pairs 6
)
```

Recorded on December 11, 2026, on Apple M4, macOS 27.2.1, with Mojo 1.1.0
and CPython 3.15.2. The wheel used sources at `a06744d` and built in 14.89 s.
Its SHA-256 was
`b07f42b2873dcc715c5d87a7f32c3ee6d67cc8f36f510c30092746a9b5a7a2cc`.
The final three-arm executable used feature tip `fdfaad6`, whose library
and Python sources match `a06744d`. The separate paired builds used the same library sources at `adeb1fd`.
Both the executable and wheel disabled FP contraction. Other work was active
on the host. Evaluation ranges describe batches within one process. Build
ranges cover separate compiler invocations. These observations do not
estimate cross-machine variation, single-call tail latency or allocator costs.
