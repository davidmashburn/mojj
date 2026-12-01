# One Mojj across phrases, Python and tabular data

Adopt one pre-alpha Mojj default. Keep the J train grammar and its ability to compose verbs. Choose the meanings of individual verbs on their merits. Make a user-defined average the first test of those choices, make user-authored phrases the goal of the Python API, and use a small sales analysis to decide how much table support belongs in the language. The average experiment has a local implementation. The vocabulary, Python and table milestones remain proposals.

## 1. Make the user's average the contract

`avg =: sum divide tally` gives the optimizer, the prompt and the typed library a common specification. I recommend Float64 division with IEEE results for zero denominators, including NaN for zero over zero and signed infinity for nonzero finite numerators. Empty sum keeps its additive identity, so empty mean becomes NaN. Keep checked integer arithmetic and right-fold reduction order. An integer average can therefore encounter intermediate overflow even when its mathematical result fits.

The initial trial found that the generic fork, typed mean, shared fold and optimized mapped mean all returned zero for an empty Float64 vector. Changing the division kernel alone would make their answers disagree. Change and test all four together. Require 3.0 for the average of 1 through 5, NaN on empty Float64 input, and agreement on rounding-sensitive and overflow fixtures wherever the same input type is supported. Exercise signed zero directly at division. Keep upstream expectations for named NumPy and SciPy operations wherever their contracts differ from core Mojj. [Twelve-phrase trial](../research/phrase-semantics-trial.md) · [Scientific roadmap](numpy-scipy.md)

Local result on macOS arm64: the Mojj CLI returned `3.0` for `avg 1 2 3 4 5`, `nan` for both `avg (i. 0)` and `mean (i. 0)`, and `0` for `sum (i. 0)`. The pinned J comparison met all 142 expectations, including the explicit differences for zero over zero and empty mean.

Keep both meanings of minus. The same `minus bind square` uses negation with one argument and subtraction with two. Give `sign` and `times` distinct roles, likewise `square` and `nand`. Before changing aliases, enumerate implicit uses in trains, choose the corresponding glyph roles, and try the revised phrases with readers. Update diagnostics, Explain, completion and vocabulary examples with the accepted roles. Reopen the case for a J dialect if a real consumer needs to run existing J source unchanged. [Valence study](../research/verb-valence.md)

## 2. Give Python a path to user-authored phrases

Ship a Pixi-local, in-process `mojj.square` first to settle library loading, owned results, logical buffer order and Python exceptions. Test an installed package from outside the checkout with a scalar and empty, reversed and zero-stride Float64 vectors. Then expose a precompiled mean to check the new numerical contract across the boundary. The macOS probe already exercised copied square inputs. Installation and native failures need their own checks. [Python API scope and probe](python-api.md)

Before adding a catalog of wrappers, prototype a Python caller preparing a phrase once and applying it to several inputs. Use `sum divide tally` and a second, previously unregistered composition. Compare an explicit compilation step with evaluation over the parsed expression. Check answers and diagnostics against Mojj, and measure preparation and repeated-call cost separately. Choose the public API after that comparison. Treat Linux packaging, standalone wheels and zero-copy buffers as later commitments driven by callers.

## 3. Let one dataset set the table scope

Start in the Mojo library. Parse CSV into whole text fields, then convert named columns using an explicit schema. Preserve `0012` and `12` as different keys. Support ordered, equal-length columns, dictionary lookup in query order, Boolean row selection and extraction of typed numeric columns for existing Mojj verbs. The first acceptance test reads the quoted sales fixture, looks up product families, selects positive-unit hardware rows and totals revenue to **16.0**. Check duplicate dictionary keys and missing lookups as explicit errors. This can proceed alongside the Python binding. [Sales fixture and table design](strings-dictionaries-csv-tables.md)

Next, try that analysis from the Mojj prompt with a host-loaded table. Use it to decide which operations need bindings and what a quoted field name means. The library can treat a key as a complete field while leaving the rank and indexing of language string literals open. Require lookup, selection, assignment/readback and Explain to work on the example before generalizing the value model.

## Where the evidence ends

Confidence is high that changing division alone would split mean behavior, and that copied Float64 interop is feasible in the tested macOS environment. Confidence is moderate in the proposed vocabulary and table surface. Reader results, a J compatibility workload, or a prompt-first data workflow could change those choices. The sales total has an independent reference calculation. A working Mojj table pipeline, arbitrary Python phrases and portable Python installation are still milestones.
