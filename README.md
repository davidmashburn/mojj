# Mojj

Mojj is a pre-alpha, J-inspired numerical library in Mojo. Its goal is to let
you write an algorithm as a short phrase of words with little punctuation.
The design goal is to compress the ideas of an algorithm until you can read
the program aloud and hear how it works. In the watershed poem,
`oldest among lowest` picks the lowest waiting pixel and breaks ties by
arrival order. Change `lowest` to `highest` and the tie rule still holds.

The phrase itself is the program. The aim is for the compiler to make it
competitive with a hand-tuned implementation. Today Mojj offers compiled
phrases and a separate typed composition API.

Mojj's design goal is to build its vocabulary from a minimal set of primitives
and show how each derived word is made. For example, `sum` is `plus insert`.
The [definition of `mean`](docs/CLI.md#read-a-named-verb) is `sum divide #`.
With one input, `#` counts the items, so the phrase reads “sum divided by
tally.” [From primitives to phrases](docs/BASIS-AT-A-GLANCE.md) traces
both halves of that definition down to the operations they use.

A phrase can also tell the compiler what to compute without prescribing
every step. For example, `numpy.sum of (numpy.isinf nor numpy.isnan)`
counts finite values. Mojj can [count them in one pass](docs/CLI.md#count-finite-values-without-a-mask)
without building either mask. See [which phrases it recognizes](docs/PRIMITIVE-BASIS.md#checked-implementations-of-point-free-phrases)
and [how the two implementations compare](tests/perf/phrase-optimizer/README.md#checked-reductions).

[The project goal](docs/PROJECT-GOAL.md) walks through a three-line example
and shows how to judge its readability and speed.

Start with [Learn Mojj with words](docs/WORDS.md) for a hands-on walkthrough, or explore [Mojj by example](docs/SHOWCASE.md) for side-by-side NumPy, MATLAB, NuMojo, Mojj, and J recipes covering array shapes, reductions, windows, and composition.

Work through a [signal filter and a neural-network training step](docs/ALGORITHMS.md) to compare Mojj with mathematical notation and executable array code.

For the argument behind the notation, read [Why terseness still matters in the age of LLMs](docs/TERSENESS.md).

## When to use Python, Mojo, or Mojj

Use **Python** for the surrounding application and when an existing library call
already says what you mean. Use **Mojo** when you need to control details such
as how a queue stores and updates its entries. Use **Mojj** when its array
vocabulary makes the algorithm easier to read and change. In the watershed
example above, a reader can change the priority rule while preserving the tie
rule by editing one word.

You can make this choice for a single calculation. A Python notebook can load
and plot a signal while calling a [prepared Mojj phrase](python/README.md)
to compute its energy. A Mojo program can likewise import `mojj` and evaluate
a phrase alongside ordinary Mojo code. If speed drives the choice, benchmark
the calculation on representative inputs.

On GitHub, Mojj examples use **bold** for verbs, *italics* for nouns, and <ins>underlining</ins> for modifiers. To read the same guides in the prompt’s colors, run `pixi run docs` and open `build/docs/README.html`. When editing a guide, you can write ordinary code fences and table code spans, then run `pixi run docs-format` to apply the formatting.

## Try the Mojj prompt

Run `pixi run mojj` from the repository root. It starts a Mojo REPL under the hood and accepts Mojj sentences directly. As you type, the prompt highlights verbs in bold cyan, nouns in green, and modifiers in underlined magenta.

<pre data-mojj="text"><code>mojj&gt; <em>v</em> =: <em>1</em> <em>2</em> <em>3</em> <em>4</em>
mojj&gt; <strong>sum</strong> <ins>prefix</ins> <em>v</em>
[1, 3, 6, 10]</code></pre>

See [the command-line guide](docs/CLI.md) for assignment, multiline input, scripts, and the equivalent Mojo REPL code.

The [measurements example](examples/declarative/README.md) builds up to variance in nine short definitions. Read `centeredEnergy is energy of centered` from right to left. Subtract the average, then sum the squares.

To [inspect a possible implementation](docs/CLI.md#inspect-a-mapped-sum-or-mean), run `bin/mojj explain --folds 'sqrt of mean of (times reflex)'`. The [timings](tests/perf/phrase-optimizer/README.md#cumulative-change) compare this spelling with `sqrt of mean of square`.

A watershed can describe its neighborhood with a small array. The ones in its footprint say where a label can spread. The poem names which waiting pixel wins a tie, which neighbors inherit its label, and when the flood is complete. Run it with `pixi run mojj run examples/algorithms/footprint-watershed.mojj`. [Read the poem](examples/algorithms/footprint-watershed.mojj) · [See the label checks and timings](tests/perf/watershed/README.md#compile-the-footprint-poem)

You can name a pattern that takes a verb. In `minus betweenNeighbors`, `minus` computes the change from each sample to the next. Pass `plus` and the same pattern adds adjacent samples for trapezoidal area. The poem defines `betweenNeighbors` in one line. [Read the neighbor measures poem](examples/algorithms/neighbor-measures.mojj)

## First example

```mojo
from std.collections import List
import mojj as jj

def main() raises:
    comptime RMS = jj.After[jj.Sqrt, jj.Mean[jj.Map[jj.Square]]]
    comptime description = RMS.describe()
    var data: List[Float64] = [3.0, 4.0]
    print(description)
    print(jj.evaluate[RMS](data))  # approximately 3.5355339059327378
```

The description is `after(sqrt, mean(map(square, input)))`. `Map` computes each
square when `Mean` requests it; the source contains one reduction loop and no
intermediate squared list. `After` applies the square root to that result.

Composition applies its inner operation first:

```mojo
comptime Pipeline = jj.Map[jj.Compose[jj.Scale[3], jj.Add[2]]]
var output = jj.materialize[Pipeline](data)  # (x + 2) * 3
```

`materialize` creates a fresh result list. The source list is not changed.

The [NumPy and SciPy subset](docs/inventory/README.md) includes scalar operators for these pipelines, vector integration and differences, and byte and text conversions. Native Float64 array words compose broadcast arithmetic, first differences, axis sums, cumulative scans, and elementwise scientific functions. See the [worked NumPy example](docs/SYNTAX.md#numpy-array-words). Typed `jj.numpy_trapezoid` and `jj.scipy_integrate_trapezoid` calls integrate a Float64 array along a signed axis with optional scalar `dx` (default 1). See the [typed slice and checks](tests/numpy/trapezoid/README.md). Mojj also exposes dense Float64 matrix products and pivoted solves, with optional Apple Accelerate dispatch. See [dense linear algebra](docs/SYNTAX.md#dense-linear-algebra) for the supported shapes and rounding contracts.

## Compiled J phrases

Readable words and J symbols share one bounded grammar and typed verb model:

<pre data-mojj="mojo"><code>comptime Words = jj.Expr["<strong>sqrt</strong> <ins>of</ins> <strong>mean</strong> <ins>of</ins> <strong>square</strong>"]
comptime Symbols = jj.Expr["<strong>%:</strong> <ins>@:</ins> (<strong>+</strong><ins>/</ins> <strong>%</strong> <strong>#</strong>) <ins>@:</ins> <strong>*:</strong>"]
var rms = Words.reduce(data)</code></pre>

Check the [argument counts](docs/SYNTAX.md#vocabulary-and-valences) when switching spellings.
With one input, `times` multiplies by one and `*` computes `sign`. With two inputs, both multiply.

Bare verb sequences form J trains. `Expr["minus square"].apply(3.0)` is -6;
`Expr["minus of square"].apply(3.0)` is -9. Composition requires `of` or `@:`.
Mean is the derived fork `(+/ % #)`. An empty vector has sum and tally zero, so its mean is NaN.

The showcase imports the shorthand with `from mojj import jj`. Wrap Mojo data
with `jj(3)` or `jj([2, 4])`. For a scalar or typed list `x`, the explicit
spelling is `Noun(x)`. Write `jj["10 - 3"]()` for a complete sentence,
`jj["-"](y)` for negation, or `jj["-"](x, y)` for subtraction. All return
nouns. To use the module and the shorthand side by side, use `import mojj`
and `from mojj import jj`. You can then name an inspectable verb with
`comptime Negate = mojj.Expr["-"]`.

Use `monad(Noun)` or `dyad(Noun, Noun)` for verb application, and `value()`
for a complete noun sentence such as `10 divide 3 plus 2`. Nouns distinguish
atoms, vectors, and higher-rank arrays with Boolean, integer, or real storage.
For example, `Expr["3 | 10"].value()` computes a residue, and
`Expr["3 -~ 10"].value()` subtracts 3 from 10. The Float64
convenience consumers are `apply`, `map`, and `reduce`. When the input list
is disposable, `Expr["+:"].map_owned(data^)` or `Expr["+/"].reduce_owned(data^)`
transfers its storage into evaluation. Pass a temporary directly, or use
`map(data)` and `reduce(data)` to keep a named input. The phrase retains its
inspectable structure through `describe()`. See the
[input ownership probe](tests/perf/ownership.md).

See [phrase syntax](docs/SYNTAX.md) for trains and composition and [compatibility](docs/COMPATIBILITY.md) for supported valences,
numerical policies, reference evidence, and limits. A bounded
[live comparison with J](tests/reference/RESULTS.md) records conformance and
performance for the compiled `Expr` API.

For differentiation, use `derivative` on a scalar verb or `ArrayGrad` on a
Float64 array sentence. The [XOR training example](tests/trials/xor-network/xor.mojo)
derives its gradients from the forward loss. The [two-file XOR example](examples/algorithms/xor/README.md)
imports a reusable dense layer and differentiates its activation in the caller.
See the [array gradient API](docs/AUTODIFF.md) and [CLI import rules](docs/CLI.md).

For [symbolic calculus](docs/CALCULUS.md), try
`bin/mojj math --dim 2 'times gradient'` to see `[y, x]`.
Add `--at 2 3` to evaluate it, or use `jj.calculus` from Mojo.
Try `bin/mojj math 'sin taylor 7 integrate 0 1'` for an exact integral
of a Taylor polynomial. The same interface supports local limits,
finite sums and forward differences.

## Working with Python and tables

The optional Python package runs `mojj.square` and `mojj.mean` in process using
compiled Mojj expressions. Use `mojj.prepare("sum of square")` to create a
reusable reduction at runtime, or `mojj.prepare("minus of square")` to return an elementwise result. Prepared array sentences also accept named Float64 ndarrays. The [worked Python example](python/README.md#prepare-an-array-sentence) adds a row offset, takes first differences, and sums along an axis. See [local installation](python/README.md#local-installation).

From Mojo, import `mojj.tables` to decode CSV fields as text, apply a schema,
look up keys, and select rows. Extract numeric columns to use them in ordinary
Mojj expressions. See the [sales example and table API](docs/TABLES.md).

For repeated edits to a numerical vector, see the [incremental mean of
squares trial](docs/INCREMENTAL.md) for the bounds, fallback rules and
measured cost of finding changed positions. The separate [Arrow buffer
trial](experiments/arrow/README.md) compares borrowed and copied columns
with both Mojj and Moxi readers. Both experiments are opt-in.

## Run locally

Install [Pixi](https://pixi.sh/), then run these commands from this checkout:

```sh
pixi install --locked
pixi run test
pixi run demo
pixi run strings-demo
pixi run package-smoke
```

On a minimal Ubuntu installation, install `gcc` and `libc6-dev` for the
syntax suite and OpenBLAS test fixtures. The dense source and package tests
compile small shared libraries with `cc` (or `CC`). Each syntax compiler invocation has
a 30-second timeout. On a heavily loaded host, use
`pixi run test-syntax --timeout-seconds 180` to allow more time per fixture.

The manual Linux workflow splits the full source test suite across jobs with
independent timeouts. Run `pixi run test` locally for the same coverage. The
[primitive trials](tests/trials/primitive-basis/README.md#runnable-mojj-checks)
also support running a single shard.

The toolchain is pinned to Mojo 1.1.0. `package-smoke` precompiles
`src/mojj` into `build/mojj.mojoc` and runs the example using that compiled
package, then runs the expression tests against that package. Python is installed
in the development environment to drive bounded compiler-failure tests; the
library and numerical execution are pure Mojo. From another project, add this
repository's `src` or precompiled `build` directory to Mojo's import path with `-I`.

<a id="current-contract"></a>

## Typed composition API

- Float64 values in contiguous `List` inputs, with runtime lengths and CPU
  evaluation.
- Scalar operations: `Identity`, `Negate`, `Square`, `Sqrt`, `Add[N]`,
  `Scale[N]`, and `Compose[Outer, Inner]`.
- Series expressions: `Input` and `Map[Operation, Source = Input]`.
- Reductions: `Sum[Source = Input]`, `Mean[Source = Input]`, and
  `After[Operation, Reduction]`.
- `evaluate[Reduction](data)` returns a scalar;
  `materialize[Series](data)` returns a new list.
- `Sum` and `Mean` fold from right to left. Each source value rounds to
  Float64 before addition, even when a lazy map computes it inside the loop.
  For example, summing a map of squares adds the rounded squares.
- An empty map produces an empty list. An empty sum returns zero. An empty mean returns NaN.
- Descriptions retain the authored tree. They do not reflect arbitrary Mojo
  function bodies or represent a runtime-editable graph.

Use `StridedView(data, start, count, stride)` to borrow selected elements of a
Float64 list. For example, `jj.StridedView(data, 4, 3, -2)` selects indices
4, 2 and 0. Index the view directly or call `view.materialize[jj.Square]()`
for an owned list of squared elements. A zero stride repeats one element.
A view observes edits and growth of its owner. Reading a selected position
after the list shrinks past it raises an error.

Use `Sum[]` or `Mean[]` to bind their default `Input` source, for example
`jj.evaluate[jj.Sum[]](data)`.

To compute two reductions from the same transformed input, pass a list or a
view to `SharedReduce`. For example, this computes the sum and mean square of
every other sample after adding one to each selected value.

```mojo
comptime Pair = jj.SharedReduce[jj.SumFold[], jj.MeanFold[jj.Square], jj.Add[1]]
var samples: List[Float64] = [2., 10., 4.]
var selected = jj.StridedView(samples, 0, 2, 2)
var pair = Pair.evaluate(selected)
print(pair[0], pair[1])  # 8.0, 17.0
```

`SharedReduce` visits inputs from last to first in logical view order. For each
input it applies the shared transform once and updates the left fold before the right. The shared
transform rounds to Float64 before either fold receives it. `SumFold` and
`MeanFold` likewise round each mapped item before adding it to the total.
Each evaluation starts with fresh state.
Implement `StreamingFold` to supply a custom accumulator. Errors propagate
from the first failing update or finish. J expression forks continue to use
their ordinary branch evaluation rules.

To compute a mean and population variance over the same source, use
`jj.PopulationMoments[Source].evaluate(data)`. For example:

```mojo
comptime Stats = jj.PopulationMoments[jj.Map[jj.Square]]
var data: List[Float64] = [-1.0, 1.0, -3.0, 3.0]
var result = Stats.evaluate(data)
print(result.mean, result.variance)  # 5.0, 16.0
```

`PopulationMoments[]` reads the input directly. It uses Welford's online
recurrence with a compensated mean update and divides by the population size.
A finite singleton has zero variance. Empty input, nonfinite mapped values,
and overflow of the running accumulators raise. Its online mean can round differently from `Mean[]`.
`Stats.describe()` retains the mapped expression.

Built-in operations are pure. Extension traits are `ScalarOp`, `SeriesExpr`,
and `ReductionExpr`; custom implementations must preserve the documented
input length and lazy evaluation contract. `SeriesExpr.read` is an internal
traversal interface whose index must already be valid.

## Scope and numerical behavior

Typed `Sum` and `Mean` group Float64 additions from the right. For three
values the sum is `a + (b + c)`.
`PopulationMoments` has its own checked, compensated recurrence, described
above. On Float64 vectors, compiled phrases can fuse scalar additions and first
differences into a single output loop. Prepared matrix expressions can also
feed those row elements directly into a pairwise sum.
[Supported fusion forms](docs/COMPATIBILITY.md#compiled-phrase-optimization) ·
[Installed Python measurements](tests/perf/fusion-research/prepared/README.md).
The tasks disable floating-point contraction;
this is not a guarantee of bitwise portability. No speedup or compiler-level
allocation claim is made without measurements.

The J verb API supports hooks, forks, shaped numeric arrays, rank agreement,
and windows. Shaped results own their storage. See the
[compatibility ledger](docs/COMPATIBILITY.md) for supported domains and limits.

In recorded validation, the full test suite, demo, and compiled-package smoke
tests passed on macOS arm64 and Ubuntu 24.04 x86-64 under Docker Desktop
emulation on Apple M4.
The [performance report](tests/perf/README.md#shared-mean-and-population-variance)
uses macOS arm64 timings.

## License

[MIT](LICENSE).
