# December 11 implementation and remaining work

The 53 commits from the December 10 main baseline through the dotted-name conversion include shipped API changes and bounded research trials. This table reconciles the 26 entries in the [work-package roadmap](work-packages.md). A trial establishes the cases described in its evidence column. [Implementation range](https://github.com/davidmashburn/mojj/compare/4d1137b...8b6983fe7c2c21cf90be1bf6a8762fa61bd45a02)

| Package | Implementation | Evidence and remaining work |
| --- | --- | --- |
| A3 · Reusable array lowering | [`29b8d94`](https://github.com/davidmashburn/mojj/commit/29b8d94) [`5a77274`](https://github.com/davidmashburn/mojj/commit/5a77274) | Two-input residual comparison and bytecode lowering. Other native hosts and broader lowerings remain open. |
| C2 · Fused convolution expression | [`8c0b03b`](https://github.com/davidmashburn/mojj/commit/8c0b03b) | Local convolution peak RSS adds evidence to C1/C2. This measures whole processes. |
| V1 · Valence reader trial | Prior baseline | Reader administration and responses are still needed. |
| I1 · Inventory sentinels | Prior baseline | Sentinel dispositions recorded on the planning baseline. |
| T1 · Named table column | [`e8265e6`](https://github.com/davidmashburn/mojj/commit/e8265e6) | Named-column prompt and Explain exercised with the sales fixture. |
| I2 · Reproducible census | Prior baseline | Planning baseline records reproducibility on macOS and emulated Linux. |
| O1 · Oracle controls | Prior baseline | Baseline records dtype, rank and shape controls. Mutation control depends on an output parameter. |
| D1 · Dtype pilot | [`a373f88`](https://github.com/davidmashburn/mojj/commit/a373f88) | Mixed Boolean mask and Int64 multiplication in both orders. |
| A2 · Axis extension | [`c1ec142`](https://github.com/davidmashburn/mojj/commit/c1ec142) | Row and column means retain the axis with existing phrase composition. General dynamic-axis syntax remains open. |
| S1 · Sampled integration | [`cbd267d`](https://github.com/davidmashburn/mojj/commit/cbd267d) [`cfa6d17`](https://github.com/davidmashburn/mojj/commit/cfa6d17) | Nonuniform Simpson and per-lane trapezoid callers. Trial numerical limits constrain generalization. |
| S2 · Dense backend portability | [`0fe3a40`](https://github.com/davidmashburn/mojj/commit/0fe3a40) [`590af38`](https://github.com/davidmashburn/mojj/commit/590af38) | Packaged native/OpenBLAS comparison on macOS. Native Linux provider timings remain open. |
| S3 · Transforms | [`fc7405b`](https://github.com/davidmashburn/mojj/commit/fc7405b) | Bounded arbitrary-length complex transform trial, including a large prime. |
| S4 · Sparse and spatial | [`491b1f9`](https://github.com/davidmashburn/mojj/commit/491b1f9) [`4180c49`](https://github.com/davidmashburn/mojj/commit/4180c49) | Forward aggregation and transposed CSR pullbacks passed independent edge and SciPy checks. Batched sparse storage and spatial APIs remain open. |
| S5 · Callbacks and state | [`4a246e7`](https://github.com/davidmashburn/mojj/commit/4a246e7) [`363b0d3`](https://github.com/davidmashburn/mojj/commit/363b0d3) | SciPy scalar callback and exact minibatch continuation in fresh processes. |
| S6 · Ecosystem obligations | [`0c83e3c`](https://github.com/davidmashburn/mojj/commit/0c83e3c) | Installed NPY round trip and separate consumer. Source revision of that wheel is unknown. |
| V2 · Vocabulary decision | Prior baseline | Vocabulary decision awaits the V1 reader evidence. |
| J1 · Deferred numeric valences | [`d0b2bd6`](https://github.com/davidmashburn/mojj/commit/d0b2bd6) [`6e7fa7f`](https://github.com/davidmashburn/mojj/commit/6e7fa7f) | Pinned integer GCD and Euclidean phrase. Shared Boolean dispatch remains a separate decision. |
| J2 · Repetition extensions | [`0eea932`](https://github.com/davidmashburn/mojj/commit/0eea932) | Power-array recurrence checked for the documented requests and seed domain. |
| J3 · Grade and sort | [`a080f06`](https://github.com/davidmashburn/mojj/commit/a080f06) [`98adfb5`](https://github.com/davidmashburn/mojj/commit/98adfb5) [`1531d4c`](https://github.com/davidmashburn/mojj/commit/1531d4c) | Integer vector and two-column row grade, plus Float64 study. Future NaN ordering policy remains open. |
| J4 · Unique and membership | [`4acdb1d`](https://github.com/davidmashburn/mojj/commit/4acdb1d) | First-occurrence order and membership tested on integer keys. Float tolerance probes bound the result. |
| J5 · Keyed group reductions | [`4acdb1d`](https://github.com/davidmashburn/mojj/commit/4acdb1d) [`99c4208`](https://github.com/davidmashburn/mojj/commit/99c4208) | Integer keyed sums and separate oblique-sum/convolution trial. |
| V3 · Select other valences for reader trials | [`afd9e03`](https://github.com/davidmashburn/mojj/commit/afd9e03) | Decrement and at-most cards, answers and corpus audit prepared. Reader benefit unmeasured. |
| P1 · Installed Python portability | [`407a788`](https://github.com/davidmashburn/mojj/commit/407a788) | Historical native Linux installed-wheel evidence. Relocation outside Pixi remains unverified. |
| P2 · General prepared calls | [`ec082e1`](https://github.com/davidmashburn/mojj/commit/ec082e1) | General prepared dyadic sales-row selection as a trial binding. |
| T2 · Table expression | [`e8265e6`](https://github.com/davidmashburn/mojj/commit/e8265e6) | Filter executes in the named table phrase. Public table syntax remains undecided. |
| T3 · Schema evolution | [`4101239`](https://github.com/davidmashburn/mojj/commit/4101239) [`a373f88`](https://github.com/davidmashburn/mojj/commit/a373f88) | Exact cents conversion, sales and mask-based credits round trip. |

## Language, differentiation and verification

- All 121 scientific phrase words now use exact dotted spellings. Native Mojo calls keep their existing names. Thirteen typed-only exports remain outside the phrase vocabulary. The migration checker covers the operation registry, editor vocabulary and stable IDs. [Vocabulary check](https://github.com/davidmashburn/mojj/blob/8b6983fe7c2c21cf90be1bf6a8762fa61bd45a02/tests/check_qualified_words.py)
- Checked polynomial extraction, differentiation and Horner evaluation are available. The Lean trials check ten mathematical identities and the exact success domain of one Int64 rewrite. An unconditional simplification can change overflow behavior. [Polynomial API and trials](https://github.com/davidmashburn/mojj/blob/8b6983fe7c2c21cf90be1bf6a8762fa61bd45a02/tests/trials/polynomial/README.md) · [Checked rewrite](https://github.com/davidmashburn/mojj/blob/8b6983fe7c2c21cf90be1bf6a8762fa61bd45a02/tests/trials/lean-checked-polynomial/README.md)
- Native ArrayGrad accepts a scoped backward rule for explicit axis-1 logsumexp. Separate experiments exercise a supplied scalar slope, a multiclass pullback, and host-selected expert branches. General callback registration and dynamic graph construction remain open. [ArrayGrad contract](https://github.com/davidmashburn/mojj/blob/8b6983fe7c2c21cf90be1bf6a8762fa61bd45a02/docs/AUTODIFF.md) · [Conditional gradient](https://github.com/davidmashburn/mojj/blob/8b6983fe7c2c21cf90be1bf6a8762fa61bd45a02/tests/trials/conditional-gradient/README.md)
- Primitive-basis trials cover signed flip and moveaxis, integer indexing and rank-generic transpose. The transpose candidate matched 80,892 typed comparisons within its admitted permutation domain. Invalid controls still distinguish the candidate and the public operation. [Transpose derivation](https://github.com/davidmashburn/mojj/blob/8b6983fe7c2c21cf90be1bf6a8762fa61bd45a02/tests/trials/primitive-basis/transpose-gather-generic.md) · [Lean index proof and limits](https://github.com/davidmashburn/mojj/blob/8b6983fe7c2c21cf90be1bf6a8762fa61bd45a02/tests/trials/lean-transpose/README.md)

## Verification at landing

The integrated demo and the 121-name inventory check passed. The conversion worker passed 57 installed Python API tests and the focused CLI, module, prompt, editor and Explain checks. Two attempts to compile the large scientific-fusion replay ended with signal 9. The complete post-conversion core and package gates, live VS Code UI and cross-platform replay were still unverified when the branches were prepared. Earlier receipts apply to their recorded revisions.

## Post-landing checks on `8b6983f`

The demo and `pixi run package-smoke` both exited 0 on macOS arm64. The full `pixi run test` exited 139 in `test-optimizer`. Its crash dump records an invalid memory access in the Mojo process. The hosted Linux workflow was cancelled, leaving verification on Linux open for this revision. [Linux run](https://github.com/davidmashburn/mojj/actions/runs/48854570314)

### Optimizer follow-up on `22c231d`

The default-mode optimizer test reproduced the Mojo process crash on macOS arm64 with Mojo 1.1.0 (`8189361e`). A build running only `check_vector_region()` from `tests/test_optimizer.mojo` failed before execution. Apple’s linker rejected a symbol for `_VectorRegion.pull` whose name contained 52,091,609 bytes, including the serialized syntax tree. The original crash dump has no symbolized stack tying its invalid access to the linker failure.

The fix identifies a vector region by phrase text, node index and session mode. It uses the same lowered tree internally. The isolated vector check passed, and `pixi run test-optimizer` passed its default and `contract=off` runs on the same Mac.

All three project checks passed on the fixed revision, including `pixi run test` with scientific fusion, `pixi run demo` and `pixi run package-smoke`. Linux verification remains open.
