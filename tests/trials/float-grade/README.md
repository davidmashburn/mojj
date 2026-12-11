# Float64 vector grade and NaN boundary (J3)

[grade.mojj](grade.mojj) contains two verbs composed entirely from existing
words. Ascending grade is `numpy.argsort`. Descending stably grades the
reversed input, maps those indices back to original positions, then reverses
the result. The two reversals preserve input order within ties. Reversing
ascending grade alone would reverse tied rows too.

[aligned.mojj](aligned.mojj) gathers an independent ID column, including tied
keys, signed zeros, infinities and adjacent Float64 values. Expected displays:

```text
[5, 1, 4, 7, 6, 0, 3, 2]
[2, 0, 3, 6, 7, 1, 4, 5]
[103, 102, 106, 104, 105, 108, 101, 107]
[107, 108, 101, 105, 104, 102, 106, 103]
```

Run `pixi run mojj run tests/trials/float-grade/aligned.mojj` to reproduce
these four displays. The CLI loaded the local `grade` module and matched
both permutations and both gathered ID vectors.

## Finding and domain

The grade permutations agree for ordinary numeric keys. NaN sign and payload
determine where the two runtimes diverge.

- **Mojj:** ascending numeric order, `-0` and `+0` tied, all NaNs tied
  after `+∞`. Descending puts all NaNs first, again as stable ties.
- **Pinned J 9.6.3 on this host:** the observations match a separate stable
  bit-order oracle: normalize both zeros, complement negative 64-bit words,
  and flip the sign bit of positive words. Negative NaNs precede `-∞`;
  positive NaNs follow `+∞`. Sign and fraction bits, including the quiet bit,
  distinguish NaNs. Descending reverses the order of these classes while
  preserving order within each equal class.

Under these two order models, the exact two-direction agreement criterion is:
NaNs have at most **one distinct encoding**, and a negative NaN must not
coexist with any non-NaN value. The harness asserts this criterion against
both actual permutations on every case. Thus the useful shared domain is
all non-NaN Float64 values (including infinities, subnormals and signed zeros),
optionally with NaNs of **one identical positive encoding**. Homogeneous
negative-NaN-only vectors also agree. Some inputs with different payloads
coincidentally match in one direction; that does not establish a shared
two-direction contract. These are one-dimensional keys with aligned Int64
IDs, not lexicographic Float64 row grade or a new public API.

The small named counterexamples below retain the full original index
permutations. IDs `[40, 10, 30, 20]` travel with the four input rows:

| Input key bits, in order | Direction | Mojj indices | J indices |
| --- | --- | --- | --- |
| `3ff0000000000000 fff8000000000000 0000000000000000 fff8000000000000` | up | `2 0 1 3` | `1 3 2 0` |
| same | down | `1 3 0 2` | `0 2 1 3` |
| `7ff8000000000001 7ff8000000000000 7ff8000000000001 3ff0000000000000` | up | `3 0 1 2` | `3 1 0 2` |
| same | down | `0 1 2 3` | `0 2 1 3` |

For example, the first ascending gather gives Mojj IDs `30 40 10 20` versus
J IDs `10 20 30 40`. The fixture preserves these divergences; it neither
normalizes away NaN bits nor changes the comparator to hide them.

## Reproduction and checks

With Pixi's supported environment activated and an existing
[checksum-pinned J installation](../../reference/README.md):

```sh
python -B tests/trials/float-grade/check.py \
  --jconsole /path/to/j64/jconsole \
  --evidence tests/trials/float-grade/evidence.json
```

Alternatively, in a checkout with its Pixi environment already available,
use `pixi run python` in place of `python`. `--mojo` selects the activated
compiler; compilation defaults to a 600-second timeout and each runtime to
the reference helper's 180 seconds. This checks the current checkout's
`src/`, not the checkout owning the reused environment. No J download or
root-level build directory is created. Trial-local sources, scripts and
binary are removed even on failure; the previous `TMPDIR` is restored.

The harness reuses the CLI's verb expansion and reference runtime pinning,
J runner, integer noun serialization, result parsing and Mojo emitter.
The existing reference floating serializer accepts only finite values and
uses approximate output comparisons, so this fixture instead constructs
Float64 storage from signed 64-bit words. J uses `3!:4` / `3!:5` and Mojo
uses `bitcast`. J's actual input dtype must be Float64, and the Mojo bit
extractor also requires a rank-one Float64 noun. Empty input stays Float64.

Every case verifies exact input words before **and after** grading. Every
direction compares full Int64 index permutations, aligned IDs, and gathered
Float64 words (including signs and NaN payloads) with both independent
stable Python oracles and the other runtime. Result rank, shape, dtype,
identities and counts are reconciled; duplicate, extra or missing records
fail. Divergences are required to match the distinct oracle predictions;
unexpected behavior in either runtime fails. The four actual sample display
lines are evaluated through Mojj's Session API as well.

The negative control evaluates `reverse of numpy.argsort` on 17 identical
keys with distinct reverse-ordered IDs. Its gathered keys are correct, but
the same assertion used for real outputs rejects both the reversed index
permutation and reversed IDs. A separate duplicate-ID case prevents ID
agreement from substituting for permutation agreement.

The deterministic bounded corpus includes:

- All 1,936 ordered pairs over 44 selected words: numeric boundaries and
  neighbors, both zeros and infinities, and eight NaN fraction patterns of
  each sign, including quiet and signaling encodings.
- All 400 length-0-through-3 vectors over seven values: both infinities,
  both zeros, `1.0`, and positive/negative canonical quiet NaNs.
- Ten named examples and controls, plus 110 seeded longer cases and eight
  longer zero-only / identical-negative-NaN cases. Numeric, one-positive-NaN,
  all-NaN, mixed and raw-random-bit families span lengths 15, 16, 17,
  31, 32, 33, 63, 64, 65, 127, 128, 129, 255, 256, 257, 1023, 1024,
  1025, 4095, 4096, 4097 and 16384.

These lengths cross Mojj's 16-element insertion-run and repeated merge
boundaries. J's internal path selection was not instrumented: a length
sweep alone does not prove which J sorting implementations ran.

## Evidence and limits

On 2026-12-11, the focused harness passed on Darwin arm64, Mojo 1.1.0
(`8189361e`), Python 3.15.2 and checksum-verified J 9.6.3, compiling revision
`363b0d32b3e094629bb0992f7e14ecdd5e62fea2` with only this trial's additions.
It reused the existing activated Pixi environment and pinned J installation:

- **2,464 cases / 180,042 input atoms**, through length 16,384.
- **3,383 matching / 1,545 divergent direction checks**; every divergence
  matches the distinct independent oracle predictions. The exact
  two-direction domain criterion held in all cases; 1,568 cases are inside it.
- **22,176 J / 19,719 Mojj records** reconciled by identity and content,
  including exact construction, nonmutation and gathered bits; all four
  aligned sample displays and both negative-control rejections passed.

[evidence.json](evidence.json) records the tested revision, source hashes,
toolchain, runtime checksums, corpus/output digests, exact counts, per-family
agreement, every divergent case/direction with its first differing index,
and seven small witnesses with full bits, permutations and aligned IDs.
Long permutations are compared in full during the run; their text is not
retained in the bounded report. Inputs and both expected full permutations
are deterministically reproducible from the harness.

Confidence is high for the checked cases and for Mojj's observed stable
numeric/NaN-bucket behavior. The J representation-order rule is an empirical
model of the pinned binary, not an exhaustive IEEE-754 or cross-platform
guarantee. A counterexample, runtime/compiler change or different sort path
would require revisiting that model and the shared domain.

Not checked: all 2^64 encodings, lengths above 16,384, other platforms,
alternate floating exception modes (signaling NaNs used the default mode),
lexicographic Float64 rows, other ranks, or performance. The core `test`, `demo` and `package-smoke` tasks were skipped
because this change adds only a trial fixture. No grammar, runtime or public
API change is proposed. The remaining design question is whether a future
grade contract should expose Mojj's NaN bucket or pinned J's bit ordering;
these results do not make that API decision.
