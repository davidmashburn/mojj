# Recipe lookup latency

`recipe_lookup.py` compares two source trees through the same `bin/mojj`
driver's `exchange` and `prepared_evaluation` helpers. Pass directories containing
`mojj/`, usually each tree's `src/`; each is the working directory of its fresh
`mojo repl`. The driver is loaded once from this checkout unless `--driver` selects
another installed `bin/mojj`. Run inside the pinned toolchain environment:

```sh
pixi run python tests/perf/prompt-latency/recipe_lookup.py \
  --before "$BEFORE_INCLUDE_ROOT" --after "$AFTER_INCLUDE_ROOT" \
  --pairs 4 --output "$HOME/.local/state/mojj/recipe-lookup.csv"
```

Choose a new output filename for every run. Raw CSV is required to be outside
this checkout and is flushed after every phase, including failed submissions.
Record the source revisions or exact patches, toolchain version, driver identity,
and relevant machine/load conditions alongside the CSV. The CSV includes the
driver file hash, include roots, and load average; it contains no summary or
performance claim.

Every pair launches one fresh REPL per arm. Pairs alternate `before, after` then
`after, before`; an even pair count keeps both positions balanced. There is no
warmup or compiler-cache purge: both arms inherit the same existing compiler-cache
configuration and may benefit from earlier runs. Each REPL gets a new session and
Python prepared-evaluation dictionary. This measures the existing shared-cache
workflow, not a cold compiler-cache comparison. Keep other compiler workloads
idle, retain timing order, and inspect variation across paired samples.

The phases are startup (process launch plus session imports), followed by these
four checked submissions, then total time through the final checked result:

| Phase | Phrase | Required output |
| --- | --- | --- |
| `square_first` | `(double of (sum of (times reflex))) 2.0 _3.0` | `26.0` |
| `sum_reflex` | `(sum of (plus reflex)) 2.0 _3.0` | `-2.0` |
| `square_second` | `(double of (sum of (times reflex))) 1.0 4.0` | `34.0` |
| `recipe_hit` | `(numpy.sqrt of numpy.var) 2.0 4.0` | `1.0` |

The first three reproduce the named-square probe; changing the literals means
the third source is compiled separately rather than using the Python evaluation
cache. The last phrase matches the registered `numpy.std` recipe; the population
variance of `2.0 4.0` is `1.0`. Use `--omit-hit` to reproduce only the three original
submissions. Compilation, evaluation, and display are included in each submission;
driver loading and REPL teardown are excluded. Durations are raw nanoseconds.
Compilation/evaluation failures, unexpected outputs, and nonzero REPL exit status
stop the run. Inspect incomplete CSVs as failed runs rather than complete samples.

## First-word filter measurements

On 2026-12-27, two pairs ran on an Apple M4 with 10 logical CPUs,
macOS 27.3 and Mojo 1.1.0 (`8189361e`). Both source trees included
the same fold-plan bound. Only [the recipe matcher](../../../src/mojj/_recipes.mojo)
differed, using the versions immediately before and after `bdd0472`.
The same driver and four submissions ran in every process. All 16
results matched. Times are seconds.

| Pair | Position | Matcher | Startup | First square | Sum | Second square | Recipe hit | Total through result |
| ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1 | Before | 20.91 | 94.80 | 122.88 | 120.48 | 91.64 | 450.72 |
| 1 | 2 | Filter | 16.56 | 13.22 | 10.85 | 10.95 | 22.85 | 74.44 |
| 2 | 1 | Filter | 16.38 | 11.28 | 11.09 | 11.93 | 26.37 | 77.05 |
| 2 | 2 | Before | 16.46 | 91.50 | 72.23 | 68.72 | 74.68 | 323.59 |

Every paired submission was faster with the filter. The first three
submissions together took 338.16 and 232.45 seconds before, versus
35.02 and 34.30 seconds with the filter. A candidate still requires a
full structural match, as the final submission exercises.

These are observations of compilation plus prompt evaluation. The
shared cache was neither cleared nor prewarmed. Other compilations
were active, with one-minute load averages from 33.7 to 140.4 across
the samples. Two pairs under that load cannot predict a typical
interactive speedup or the cost of a kernel alone.
