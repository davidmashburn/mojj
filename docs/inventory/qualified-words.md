# Qualified scientific words: step 4 inventory

Candidate audit, December 11, 2026. Source: `f30ea6a3ebf17a0309f3d786586aecbb89c3e7bb`; planning: `9d6b4c2195e03658f46d4a76bfb031f87573c15d:plans/qualified-library-words.md`, step 4. No vocabulary conversion is included.

## Exact set and public paths

[qualified-words.csv](qualified-words.csv) contains **121 phrase words and 13 typed-only exports**, with registration locations, exact public paths, qualified-alias status, compiled-phrase status and verified named-preparation forms. Every phrase word has exactly one matching public path in [scientific.csv](scientific.csv). The [census provenance](README.md#inventory) pins NumPy 2.5.5 and SciPy 1.18.0; this audit did not refetch packages or inventories.

| Operative registration family | Flat words |
| --- | ---: |
| `UnaryRegistry` | 56 |
| `PREDICATES` | 7 |
| `REDUCTIONS` | 11 |
| `SCIENTIFIC_DYADS` | 13 |
| `_AxisRegistry` | 22 |
| Additional direct tokenizer branches | 12 |
| **Distinct phrase words** | **121** |

The checker follows the actual tables used by [_syntax.mojo](../../src/mojj/_syntax.mojo), including [numpy_unary.mojo](../../src/mojj/numpy_unary.mojo), rather than counting all wrappers, imports or upstream names. `numpy_take_along_axis` appears in a direct branch too and is counted once, under axis words. Both existing qualified aliases (`numpy.sum`, `scipy.special.entr`) resolve to members of this set: **119 target qualified spellings remain unregistered**. The probe checks acceptance of the two and exact rejection of every other mapped qualified spelling.

Preserve identifier underscores: `numpy_count_nonzero` → `numpy.count_nonzero`, `numpy_take_along_axis` → `numpy.take_along_axis`, `scipy_special_log_expit` → `scipy.special.log_expit`, `scipy_special_log_softmax` → `scipy.special.log_softmax`, and `scipy_integrate_cumulative_trapezoid` → `scipy.integrate.cumulative_trapezoid`. `scipy.special.log.expit` is fabricated and rejected. This evidence matching does not authorize a general dots-to-underscores parser fallback.

Public synonyms do not add phrase registrations: use `numpy.asinh/acosh/atanh`, `numpy.absolute`, and `numpy.min/max` for their existing flat words; do not silently add `arcsinh/arccosh/arctanh`, `abs`, or `amin/amax`. NumPy and SciPy `cbrt`/`log1p` words share kernels but retain their distinct public paths; likewise the two trapezoid words. Shared kernels do not establish identical library contracts.

The typed-only set is `numpy_concatenate`, `numpy_interp`, `numpy_moveaxis`, `numpy_stack`, `numpy_swapaxes`, `numpy_where`, six `scipy_spatial_distance_*` exports, and `scipy_sparse_csr_matvec`. The first twelve map uniquely to `numpy.*` and `scipy.spatial.distance.*` paths. **CSR is the only unresolved mapping:** the local [packed CSR adapter](../../src/mojj/sparse_csr.mojo) has no identically named upstream callable. The census includes `scipy.sparse.csr_matrix.dot` and `scipy.sparse.csr_array.dot`; choosing either changes the interface being named. Do not invent `scipy.sparse.csr.matvec` or expose this typed adapter as a phrase word during conversion.

## Support actually verified

Mojo **1.1.0 (8189361e)**, matching `pixi.toml`: all 121 flat words parse and instantiate compiled `Expr` descriptions; all 87 index-table entries match their operative registry indices. The 13 typed-only names fail static phrase lookup and remain ordinary `NAME` nodes in session parsing. This verifies registration/lowering, not numeric execution of every word or every valence.

Native `prepare_phrase` successfully constructs a named sentence for every flat phrase word: **98 monad-only, 22 dyad-only, one both (`numpy_average`)**; equivalently 99 named monads and 23 named dyads. None of the 121 bare scientific verbs prepares. CSV `prepared_named` refers to construction of `word A` / `A word B`, without binding or executing arrays. Pilot qualified programs equal their flat controls. Installed Python execution was not run.

## Distinct old-spelling positions

Unit: one complete known flat-word token at a path and UTF-8 byte offset in the audited revision, including repeats on one line; no substring matches inside longer identifiers. The checker reads tracked paths and their contents from an isolated checkout of `f30ea6a`. An independent count at the later feature revision `9de33a0` found 9,823 positions in 335 files. The table below uses the original revision. **9,820 positions / 333 files**: 5,991 authored positions / 304 files, 1,037 active generated positions / 9 files, and 2,792 frozen positions / 20 files. Typed-only spellings are excluded from this conversion denominator.

| Area | Files | `.mojj` source | Source strings | Host identifiers/paths | Docs/comments | Frozen |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| examples | 1 | 1 | 0 | 0 | 0 | 0 |
| primitive-basis trials | 34 | 76 | 23 | 40 | 200 | 0 |
| other trials | 36 | 3 | 19 | 22 | 23 | 120 |
| performance drivers/evidence | 64 | 13 | 251 | 171 | 53 | 2,672 |
| other tests | 146 | 0 | 2,150 | 1,845 | 144 | 0 |
| Python API/tests/docs | 4 | 0 | 460 | 100 | 170 | 0 |
| editor | 3 | 0 | 197 | 0 | 5 | 0 |
| prompt | 1 | 0 | 132 | 0 | 0 | 0 |
| native library | 34 | 0 | 212 | 430 | 0 | 0 |
| other docs/root | 10 | 0 | 0 | 0 | 288 | 0 |
| **Total** | **333** | **93** | **3,444** | **2,608** | **883** | **2,792** |

Source strings include Mojj programs (including f-strings), descriptions, diagnostics, registry names, test labels and generated host source; **2,921 are authored and 523 generated**. They are not all executable phrases or replacement targets. Host identifiers (2,176 authored + 430 generated) are native function/import names and stay a separate API decision. The other two host positions are `numpy_sort.mojo` filenames in the actively applied `sort/plain-merge.patch`; preserve these paths. Markdown mixes phrase and host examples and is kept separate. Generated origin is identified by output headers and the active NumPy JSON fixture; frozen evidence includes CSV/log/text results, historical JSON and `lean-transpose/checked/`. [check_transpose.py](../../tests/trials/lean-transpose/check_transpose.py) generates that checked snapshot anew and records source hashes: rewriting its old evidence would invalidate provenance. `tests/numpy/fixtures.json` is active generated data, not historical evidence.

The 93 active `.mojj` positions are in 20 files: XOR `layers` (1); watershed `choice`/`step` (12/1); integer `grade`/`keys` (1/2); and 15 primitive-basis trials (76). The raw audit identifies every file/offset. The 50 positions in the retained Lean-transpose instrumented `.mojj` file are frozen, as are 51 in its recorded Mojo drivers.

There are also **19 phrase-building source sites** without a complete old word: 13 in `python/tests/test_api.py`, four NumPy generators (`generate`, `reductions`, `scans`, `unary`), and two prepared-performance drivers (`prepared-axis`, `prepared-borrow`). The checker reports these separately from token counts, plus two host-name builders and two discovery filters. In particular, [generate.py:234](../../tests/numpy/generate.py#L234) flattens an already-qualified upstream operation, and the scan/reduction/unary generators reuse a variable for both phrases and native calls. Split those uses during conversion; changing the variable wholesale would fabricate native calls such as `jj.numpy.sum`.

## Collisions and coordinated consumers

Both roots were tested with local `numpy` and `scipy` noun bindings: qualified evaluation still selects the registered scientific word. The module qualifier also preserves scientific paths inside a prefixed local scope. **Actual namespace conflicts:** `import numpy` and `import scipy` are reserved for scientific roots; `import i` and `import o` conflict with J `i.`/`o.`. The checker verifies all four exact errors before file loading. Qualified definitions and modifier parameters are reserved; unknown full paths do not fall back to module or attribute lookup.

The native pilot test and extra probe passed `i. 2 3`, `o. 1`, `.5`, `numpy.sum.5`, `scipy.special.entr.5`, `+/ . *`, `+/.*`, `+/i.3`, and adjacent parentheses. Whitespace around dots does not qualify names. **No valid J regression was found in these cases.** A greedy qualified scan consumes `.times`, but `numpy_sum.times` and `scipy_special_entr.times` already fail because the implemented dot conjunction only accepts `+/` and `*` ([supported_dot](../../src/mojj/_syntax.mojo#L1483)); they are not evidence of a newly broken valid phrase. Future generalized dot support would need a lexical decision.

The following must move together; token searches alone miss several consumers:

- Exact source-name normalization and lookup: `_scientific_names`, `_syntax` tables/direct branches, and raw source-name derivative dispatch for six NumPy unary words (`_syntax:801–822`). Registering spellings alone leaves derivative recognition behind.
- Compiled/session lowering and display: [strings:135–138](../../src/mojj/strings.mojo#L135) recovers registry indices from source names; [strings:339–348](../../src/mojj/strings.mojo#L339) preserves only the two pilot descriptions. Typed `Implementation.describe()` labels need not be renamed. In contrast, `_optimizer:57` compares **local noun `NAME` nodes**, and `_session:76` looks up named nouns; those raw-name consumers must retain local-name semantics.
- Prepared array lowering: [array_runtime](../../python/array_runtime.mojo) has raw-name dyad/predicate/reduction lookups and fused truth-composition lookups; unary lookup alone normalizes the pilot. Keep serialized registry order/indices stable.
- CLI discovery and module qualification: `mojj_prompt` verb/axis sets, qualified vocabulary, completion/highlighting, and `mojj_modules._NATIVE_WORDS`; assignment guards and explanation spans in `bin/mojj` also consume names. Axis capability must stay attached to the same operations.
- VS Code `vocabulary.json` (154 old positions), completion tests and CLI-driven highlighting/explanation. Vocabulary parity is enforced by `tests/test_cli.py`; editor completion replacement ranges must retain internal underscores and all path segments.
- Active `.mojj` controls, compiled/session tests, Python prepared strings/expected descriptions/errors, and generators/replays/active fixtures. `python/tests/test_api.py` has 455 complete-word string positions plus 13 builders. Preserve ordinary native calls and frozen records; update documentation according to whether it describes phrases or host APIs.

## Smallest practical retirement point

**Recommendation, high confidence:** after pilot acceptance, retire flat **phrase acceptance in the same atomic vocabulary-wide change** that installs all 121 exact qualified spellings and migrates the coordinated active consumers above. This is the smallest practical point: native, prepared, CLI, editor and authored controls then use one public vocabulary, without a second compatibility release. Private canonical labels and public typed function names can remain underscored; registry indices stay stable. Do not broaden the pilot first while leaving these consumers unsynchronized.

Consequences: external old phrases and replaying frozen source on the new parser will fail; use their recorded revision for historical reproduction. Remove old spellings from discovery too. Decide whether retired words remain explicitly reserved/rejected in sessions or become ordinary local names—otherwise a former verb can silently become a session lookup. A requirement to support external flat phrases, a new valid J counterexample, or failed installed-Python/pilot gates would change this recommendation and justify a bounded compatibility interval. This audit does not choose that policy or perform retirement.

## Reproduce and limits

Run the [checker](../../tools/audit_qualified_words.py) from a clone containing `f30ea6a`. It opens a temporary local checkout at that revision for the registry, upstream inventory, module checks, token census and native probe. It reads the mapping CSV alongside the checker. An audit directory outside the repository retains the per-occurrence and builder tables, summary, generated probe and compiler log.

```sh
audit_dir=$(mktemp -d)
pixi run python3 tools/audit_qualified_words.py --audit-dir "$audit_dir" --verify-prepared
```

The static audit can also run under Python 3.11+ without `--verify-prepared`. That mode records `prepared_verified=false`.

Observed: native probe PASS; verified checker PASS; prompt/highlighter 16 passed, one optional `prompt_toolkit` integration test skipped; editor unit tests 28 passed. A separate replay committed all three audit artifacts to a temporary clone and invalidated its working registry. The checker still reproduced every historical subtotal and the native preparation results using the pinned sources. Full CLI/REPL transport, installed Python wheel/array execution, interactive editor UI, every operation's numerical semantics, upstream re-fetch, `pixi run test`, `demo`, `package-smoke`, and primitive-basis execution were not run.
