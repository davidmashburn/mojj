# Dotted names for scientific library words

Proposed for implementation on `main`. Baseline inspected December 10, 2026 at [81c103d](https://github.com/davidmashburn/mojj/tree/81c103daace6296c3396cdb31ddce101e18ac2a4). Dots are the chosen spelling. The lookup and rollout below are proposed.

## What a phrase means

```text
numpy.sum axis 0 A
entropyTerms is numpy.sum of scipy.special.entr
entropyTerms A
```

The reader can identify the numerical conventions from the names and the evaluation structure from `axis` and `of`. Adding a library verb takes one qualified name. Adding a bare core word remains a separate language decision. Keep core-basis accounting and library coverage distinguishable in the inventory. Qualifying an existing operation earns no additional derivation or compatibility credit.

Resolve each complete spelling to one registered phrase operation, retaining its valence, axis rules, dtype and shape contract, and expression structure. A missing word fails at its source position and identifies the attempted name. Local bindings such as `entropyTerms` still use simple names. Reserve qualified definitions for the library in this slice. An ordinary binding named `numpy` must have no effect on `numpy.sum`.

J supplies the precedent that a qualified word composes as a verb. Its locales also support search paths, indirect lookup, and object state. Mojj's pilot needs only exact lookup. Imports, user modules, runtime member access, and host package loading can each wait for a separate use case. [J locales](https://jsoftware.com/help/learning/24.htm)

## First implementation slice

1. Start from current `main`. Trace `numpy_sum` and `scipy_special_entr` from token recognition through description, lowering, and prepared execution. The tokenizer currently gives `i.` and `o.` special treatment and scans ordinary names through letters, digits, and underscores. Several lookup paths consume scientific names. Audit downstream code that recovers a name from the source span. [Parser](https://github.com/davidmashburn/mojj/blob/81c103d/src/mojj/_syntax.mojo) · [Prepared phrases](https://github.com/davidmashburn/mojj/blob/81c103d/python/README.md)
2. Recognize contiguous identifier segments under the registered roots `numpy` and `scipy`, with a period between segments. Preserve underscores within a segment, as in `log_expit`. Register the two pilot spellings explicitly against their existing operation identities. Blindly replacing dots with underscores would also accept invented paths such as `scipy.special.log.expit`. Keep the original source spans and the qualified identity available for descriptions and diagnostics.
3. Carry the two words through CLI/session execution, installed Python phrase preparation, prompt help/completion, and VS Code completion and highlighting. Completion after `scipy.special.` should suggest available phrase words. A typed-only Mojo export must acquire a phrase implementation before appearing here. Keep host API naming as a separate decision. [Prompt](https://github.com/davidmashburn/mojj/blob/81c103d/bin/mojj_prompt.py) · [Editor vocabulary](https://github.com/davidmashburn/mojj/blob/81c103d/editors/vscode/vocabulary.json)
4. Use the current underscore spellings as pilot controls. After acceptance, inventory the remaining phrase-visible scientific words, map each to its documented upstream path, and convert trials, examples, editor entries, and prepared fixtures together. Decide the retirement point for flat spellings before expanding the pilot. The pilot creates no permanent alias commitment.

## Acceptance checks

| Scenario | Evidence required |
| --- | --- |
| Axis and composition | For a 2-by-3 input, compare `numpy.sum axis 0 A` with the existing axis-0 sum, checking the three output values and dtype. Run the named entropy composition above on positive Float64 data, compare with the flat-spelling control, and inspect the description for both operations in order. Repeat the underlying expressions through installed Python. |
| Exact lookup | Try an unknown word, an extra path segment, and an attempted qualified assignment. Check the failing span. Bind a local named `numpy` and verify the qualified sum still resolves. |
| Periods in existing syntax | Exercise `i. 2 3`, `o. 1`, a decimal literal, and the documented `+/ . *` inner product. Check an adjacent punctuation form from the existing J syntax suite too. Whitespace around a period must never silently qualify a name. [Syntax examples](https://github.com/davidmashburn/mojj/blob/81c103d/docs/SYNTAX.md) |
| Discovery | Complete both pilot words in the prompt and editor, apply the completion after a partially typed segment, and run the resulting phrase. Inspect highlighting and ensure the default bare-word suggestions stay focused on the core. |
| Regression gates | Run the repository core test, demo, and package-smoke tasks, the installed prepared-phrase checks, and affected editor tests. Run the primitive-basis trials when converting their source spellings. |

Proceed to the vocabulary-wide conversion once both pilot words compose, execute, and describe correctly through their supported entry points. Revisit the grammar if a valid existing J phrase changes meaning.
