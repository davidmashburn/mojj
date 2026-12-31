# What would a bracket literal replace?

**Current behavior.** The native session parser already accepts
`[1, 2, 3] 9`. It evaluates to `[1, 2, 9]`. The word spelling
`left 1 append 2 append 3 right 9` gives the same result. Changing
spacing around the brackets and commas did not disambiguate this phrase.
Treating balanced brackets as delimiters would change some legal programs.

The [complete transcript](readings.txt) includes parser errors and runtime
errors separately. These are selected examples on Mojj `a65aa6b5`.

| Source | Current reading |
| --- | --- |
| `[1, 2, 3]` | Incomplete phrase |
| `[1, 2, 3] plus 9` | Vector `[1, 2, 9]` |
| `[1 2 3] 9` | Scalar 9 |
| `[square, double]` | Verb |
| `[square, double] 3` | Singleton vector `[36]` |
| `([square, double]) 3` | Parse error on the valence of double |
| `[[1, 2], [3, 4]]` | Verb |
| `[[1, 2], [3, 4]] 9` | Vector `[1, 3, 9]` |
| `[7]` and `[7] 9` | Incomplete phrase and scalar 9 respectively |
| `[]` and `[] 9` | Verb and scalar 9 respectively |
| `list[1,2] 9` and `list [1,2] 9` | Both yield 7 when the name list holds 7 |

The scanner in `src/mojj/_syntax.mojo` lines 1471–1477 and 1509–1516
recognizes left, cap, right, ravel/append, stitch and laminate. The probe
checks all six. An introducer made of an ordinary name could also capture
a user binding. Waiting to see whether the old parse fails would give a
literal a different interpretation when a caller appends an argument.

## How much checked-in source is exposed?

A byte scan of **147 tracked .mojj files**, 8,566 physical lines, found
zero `[` and zero `]`. Reinterpreting bracket-containing expressions
alone therefore has no direct textual candidates in that corpus. Eight
files contain commas on 14 lines. Thirteen lines start with `#` after
whitespace. The other is `,. source` in
`tests/trials/primitive-basis/assemble-items.mojj` line 90, a stitch
that a global comma change could affect. The leading-hash count is a
lexical description only, since hash is also a verb. This scan neither
parses the files nor covers embedded Mojo/Python strings, generated code,
interactive sessions or other people's programs. It cannot estimate the
number of users affected.

## A disjoint alternative to test

Reserve **`;[`** only if a separate array notation is worth pursuing.
The first byte currently fails as an unsupported token in all five native
probes, and no tracked .mojj file contains the pair. Keep comma's existing
meaning outside an introduced literal. Leave verb assembly separate until
its axis, type and shape behavior have a contract.

[check.py](check.py) tries only complete introduced sentences. It reads a
restricted JSON integer vector or rectangular matrix and sends the
equivalent shape and row-major values to the existing native evaluator.
The last six transcript lines cover the following cases in order.

| Proposed input | Existing sentence |
| --- | --- |
| `;[]` | `0 reshape (iota 0)` |
| `;[7]` | `1 reshape 7` |
| `;[1, 2, 3]` | `3 reshape 1 2 3` |
| `;[[1,2],[3,4]]` | `2 2 reshape 1 2 3 4` |
| `;[[-3],[4]]` | `2 1 reshape _3 4` |
| `;[[],[]]` | `2 0 reshape (iota 0)` |

The adapter caps input at 100 characters and integer magnitudes at 999.
It rejects missing markers, mixed rank, ragged rows, booleans, fractions,
verb members and trailing applications. It does not implement a native
grammar, nested expressions, debugging spans, prompting or formatting.
The trial establishes an alternative spelling for these selected shapes.
It supplies no readability evidence.

The [literal inventory](demand.md) adds examples and a scan of quoted
Mojo arguments. A [separate matrix trial](rows/README.md) uses the same
introducer with Poem strands and a separator between rows. These are
alternative proposals with different readings of a singleton.

## Replay

From the planning tree, point `MOJJ` at a checkout with the commit below
and an existing Mojo 1.1.0 Pixi environment.

```sh
python3 -B research/brackets/check.py "$MOJJ"
```

The driver extracts source and .mojj blobs from Git commit
`a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e` in a temporary directory.
It compiles [reading.mojo](reading.mojo) plus the six translated sentences
with the checkout's installed compiler. Native `parse` uses session mode
and `evaluate` runs the authored tree with optimization disabled. The
driver checks the entire transcript including error text and one
floating-point rendering. Tested on macOS arm64. Differences in diagnostics
or numerical formatting on other platforms require inspection.
