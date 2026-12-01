# Sign, multiplication, square and NAND

If adopted, give Mojj one default vocabulary in which `sign` is unary, `times` is binary, `square` is unary and `nand` is binary. Give their glyph synonyms the same contracts. This is a research recommendation, not an implemented language change. It deliberately gives up some valid J expressions; a permanent second dialect is not the recommendation.

Confidence is **high** in the current behavior and the local compatibility analysis, and **moderate** in the recommendation. Actual reader performance could change the recommendation. No human trial has been run.

## Current implementation and proposed roles

The audit used the Mojj checkout at `f436f511d121f6ed5eab9a23a685ee7864ed0594`, on 2026-12-01, with the pinned Mojo 1.1.0 toolchain on macOS arm64. The relevant tracked parser, verb, expression and optimizer files had no diff from that revision. Unrelated work appeared concurrently in `pixi.toml` and new table/Python files; the toolchain pin and audited implementations were unchanged. Live probes below ran through the checkout's CLI, rather than a packaged build.

| Spelling | Current one-argument call | Current two-argument call | Proposed default |
|---|---|---|---|
| `times`, `*` | Elementwise sign | Multiplication | Multiplication only |
| `sign` | No reserved primitive; available as a session name | No reserved primitive | Sign only |
| `square`, `*:` | Elementwise square | Boolean NAND | Square only |
| `nand` | Elementwise square | Boolean NAND | NAND only |
| `×` | Not accepted by the ASCII language | Not accepted | If introduced, a binary synonym of `times`; test separately |

Keep `*` as a binary ASCII spelling and `*:` as a unary ASCII spelling if these glyphs remain in the new default. Do not retain their old second meanings as hidden exceptions. Use the words `sign` and `nand` until a separate glyph trial justifies additional symbols. This assigns roles without claiming that `×` is easier to read or distinguish from the variable `x`.

Current aliases collapse before evaluation: [`times` becomes `Kind.TIMES`, while both `square` and `nand` become `Kind.SQUARE`](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/src/mojj/_syntax.mojo#L554). [The glyphs select those same kinds](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/src/mojj/_syntax.mojo#L708). [`Times`](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/src/mojj/verbs.mojo#L218) supplies sign and checked multiplication; [`Squared`](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/src/mojj/verbs.mojo#L391) supplies square and delegates its dyad to NAND. Descriptions consequently lose the choice between `square` and `nand`.

This proposal changes argument contracts, not numeric kernels: preserve checked integer arithmetic, Float64 behavior, array agreement, rank rules, Boolean-domain checks and NAND's lack of an empty insertion identity. Adding `sign` also reserves an existing name: `sign =: 17` followed by `sign` currently succeeds. Include that collision in adoption costs rather than treating the word as unused.

## Implicit calls are the important boundary

A unary call of a derived phrase does not imply that every primitive in it is unary. The [hook implementation](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/src/mojj/verbs.mojo#L725) uses the left verb dyadically and the right verb monadically in **both** calls. The [fork implementation](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/src/mojj/verbs.mojo#L753) uses a dyadic middle verb; its outer verbs receive one argument in a unary fork and two in a binary fork.

| Existing phrase | Required target roles | Effect of the proposed split |
|---|---|---|
| `(times square) 3`; `2 (times square) 3` | Binary multiply, unary square in both calls | Both survive: 27 and 18 |
| `(plus times) _3` | Unary sign in the hook's right branch | Rewrite that occurrence as `sign` |
| `(times plus square) 3` | Unary sign, then unary square, with binary plus between their results | Rewrite the first word as `sign` |
| `(plus times minus) 3`; `2 (plus times minus) 3` | Binary multiplication at the fork's center | Both survive: −9 and −5 |
| `(identity square identity) 1` | Binary NAND at the fork's center | Rewrite `square` as `nand` |
| `(square plus identity) 1`; `0 (square plus identity) 1` | Unary square in the first call; binary NAND in the second | First survives; second needs a separate phrase using `nand` |
| `(nand times square) 3` | Unary square through the word `nand` | Rewrite the first word as `square` |
| `square insert 1 1` | Binary NAND as the insertion combiner | Rewrite the operand as `nand`; the result is not a sum or list of squares |
| `sqrt of mean of square`; `minus bind square` | Unary square, including the binary call of the verb bond | Survive this split |

The reusable dyadic fork above is a real compatibility cost: one existing spelling can supply both square and NAND depending on the train's call. The recommendation accepts losing that pairing, while retaining both calls of derived phrases whose components support them. A `square`/`nand` split does **not** resolve hook versus composition: `(minus square) 3` remains −6, whereas `(minus of square) 3` remains −9.

Validation must preserve written roles until it checks all required calls. Merely renaming `Kind.SQUARE`, checking the outer call, or checking only executed loops is insufficient. Current `square insert 1` returns Boolean `True` without invoking the combiner, while empty insertion errors. Current `(times repeat 0) 3` returns 3 without invoking sign. Under the proposal, reject an insertion whose operand lacks a dyad and a unary repeat whose operand lacks a monad, regardless of input length or repetition count. A valid binary repeat of binary `times` still accepts count zero.

Check host consumers and fast paths too: [`Expr` selects the shared implementation types](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/src/mojj/strings.mojo#L126), while [the optimizer recognizes square by kind](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/src/mojj/_optimizer.mojo#L37). A named `nand` must not acquire a square monad through optimization, singleton insertion, a saved definition or a host convenience method. `Expr.reduce` calls a phrase monad and requires a scalar result; it is not a synonym for the `insert` modifier.

## Corpus and example impact

The current reference corpus contains **142 cases**. **26** contain `*` or `*:`; an additional case uses the unrelated `*.` AND glyph. None of those 26 uses the target word spellings. The following counts are a manual trace of the existing parse and modifier rules under the **target-only** restrictions above, holding all other primitive and modifier contracts constant. They are not results from a candidate interpreter or a full J comparison.

| Classification | Case IDs | Count |
|---|---|---:|
| Change required | `long-train`: `+ - * % +` invokes `*` monadically inside the nested fork. `nand`: `1 *: 1` invokes `*:` dyadically. | 2 |
| Unary square remains valid | `hook`, `composition`, `hook-dyad`, `fork`, `cap`, `rms`, `verb-bond`, `scalar-matrix-bond` | 8 |
| Binary multiplication remains valid | `fork-dyad`, `empty-product`, `whole-compose`, `rank-atop`, `table`, `dot-vector`, `dot-matrix`, `empty-contraction`, `dot-disagree`, `dot-float-matrix-vector`, `dot-float-vector-matrix`, `dot-float-matrix-zero-columns`, `repeat-one-empty-insert` | 13 |
| Composition inside insertion still calls square monadically | `modifier-binding`, `grouped-modifier` | 2 |
| Hook still calls square monadically | `repeat-train` | 1 |

Thus **24 of 26 target-bearing cases retain their required roles**. “Remain valid” preserves the existing expected status, including the intended shape error in `dot-disagree`. This is a small in-repository compatibility denominator, not an estimate of external migration cost. The full proposal in [the broader valence study](verb-valence.md) changes other families too; these counts do not predict its total impact.

The nontrivial safe insertion cases matter: `*:@+/` and `*:@(+/)` have different grouping and results, but in both the binary combining phrase calls square **monadically** after plus. A search for `*:` near `/` would misclassify them. Similarly, `(* ^: 1)/` uses multiplication dyadically and retains its empty identity.

All target uses in the bundled examples survive this split. [`examples/strings.mojo`](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/examples/strings.mojo) uses unary square in RMS, hooks and composition. [`neural_step.mojj`](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/examples/algorithms/neural_step.mojj) uses unary square for loss and binary multiplication, including `times table`. [`fir.mojj`](https://github.com/davidmashburn/mojj/blob/f436f511d121f6ed5eab9a23a685ee7864ed0594/examples/algorithms/fir.mojj) uses binary multiplication through `dot`. The typed RMS example uses the separate host `Square` expression and does not depend on these phrase aliases. This says nothing about other proposed restrictions, such as splitting `prefix` from `infix`.

Missing coverage is concentrated around the proposal: explicit unary `times`, unary `nand`, binary `square`, the future reserved `sign`, the two calls of a fork whose branches change roles, and modifier bypasses on empty/singleton data and zero repetition. Existing alias tests mostly compare descriptions, which cannot establish spelling-specific contracts after aliases collapse.

## Runnable probes and observed results

Run from the Mojj repository root. These commands exercise the current implementation. Rejection in the proposed vocabulary is an inference from its declared contracts; no proposed interpreter ran.

```sh
pixi run mojj <<'MOJJ'
times _3 0 4
* _3 0 4
2 times 3
2 * 3
square 3
nand 3
1 square 1
1 nand 1
1 *: 1
(plus times) _3
(times plus square) 3
(plus times minus) 3
2 (plus times minus) 3
(times square) 3
2 (times square) 3
(identity square identity) 1
0 (square plus identity) 1
(square plus identity) 1
(nand times square) 3
square insert 1 1
square insert 1
(+ - * % +) 2
(times repeat 0) 3
sign =: 17
sign
MOJJ
```

Observed outputs, in that order, were:

```text
[-1, 0, 1]
[-1, 0, 1]
6
6
9
9
False
False
False
-4
10
-9
-5
27
18
False
2
2
81
False
True
1.5
3
17
```

The assignment is silent. Two additional probes produced errors: `square insert i. 0` reported `nand has no empty insertion identity`; `sign 3` reported `Mojj syntax at byte 0: incomplete or unsupported J phrase`. Each is runnable as its own line through `pixi run mojj`; an error makes a redirected CLI run exit nonzero.

For a reproducible target inventory:

```sh
python3 - <<'PY'
import json, re
from pathlib import Path
cases = json.loads(Path('tests/reference/cases.json').read_text())
target = re.compile(r'\*(?!\.)|\b(sign|times|square|nand)\b')
selected = [c for c in cases if target.search(c['expression'])]
print(len(cases), len(selected))  # observed: 142 26
for c in selected:
    print(c['id'], c['mode'], c['expression'])
PY
```

Additional direct checks passed: `pixi run strings-demo` printed RMS `3.5355339059327378`, hook `-6.0`, composition `-9.0` and negated squares `[-9.0, -16.0]`; the neural script printed losses `2.0` and `0.04500000000000001`; the FIR script printed `[11, 22, 44]`. The strings demo emitted existing unreachable-code warnings around compile-time assertions. No source implementation was changed for this audit. The full test suite, demo task, package smoke suite, live pinned-J comparison, performance measurements, Unicode execution and human reader trial were not run.

## Reader materials: administer without the analysis or answer key

This is a short specification-comprehension exercise. It can be administered before implementation, but that cannot test actual diagnostic quality or recovery in an editor. Randomly assign card A or B, balancing prior J experience where possible. Give the same training time and shared grammar to both groups. Record first answers before revealing author intent, allowing execution or providing help. Do not describe either card as simpler, safer or preferred.

**Card A.** `times` takes one argument to return its sign, or two to multiply. Both `square` and `nand` take one argument to square it, or two to perform Boolean NAND. `*` means `times`; `*:` means `square`. `sign` is not an operation word in this card.

**Card B.** `sign` takes one argument to return its sign. `times` takes two arguments to multiply. `square` takes one argument to square it. `nand` takes two arguments to perform Boolean NAND. Other argument counts are unsupported. `*` means `times`; `*:` means `square`.

**Shared reference.** `_4` means negative four. Sign returns −1, 0 or 1. NAND returns false only when both Boolean inputs are true; 0 and 1 are valid Boolean inputs. `identity` returns its argument with one input and the right argument with two. `plus` returns its argument with one input and adds with two. These other contracts are held fixed to isolate the four operation words. Evaluation is right to left. Parentheses delimit phrases.

For a two-verb phrase, `(f g) y` means `y f (g y)`, while `x (f g) y` means `x f (g y)`. For a three-verb phrase, `(f g h) y` means `(f y) g (h y)`. A required operation with an unsupported argument count rejects the phrase; it does not silently choose another operation.

**Prediction sheet.** Without running code, give the value or write “unsupported.” Name the operation performed by `times`, `square` or `nand` in each phrase, and give confidence from 0 to 3. The two calls in item 4 are separate predictions.

1. `times _4`
2. `nand 6`
3. `1 square 0`
4. `(times square) 3` and `2 (times square) 3`
5. `(times plus square) 3`
6. `(identity square identity) 1`

**Repair sheet, shown after predictions are recorded.** The intended computations in items 1, 2, 3, 5 and 6 are respectively sign, square, NAND, sign-plus-square, and NAND of an input with itself. Repair any unsupported expressions under your card. Then inspect `times samples`, where `samples` is `_4 0 7`: the author intended to multiply every sample by 2. State whether the expression meets that intent, and give a corrected expression if needed.

Record prediction correctness as counts out of **seven**, separating the **five** role-conflict predictions from the **two** safe train calls. Record author-intent recognition, successful repairs, time, documentation lookups and help separately. An unsupported answer that the reader cannot repair is different from successful error prevention. Report raw participant counts and prior experience; a small pilot does not estimate general population effects. If the split improves conflict predictions but obstructs safe trains or repairs, revise the teaching or policy and retest. A separate, counterbalanced word-versus-glyph trial is needed before attributing any result to notation.

## Answer key: keep separate from readers

| Item | Card A | Card B | Repair under B for the stated intent |
|---|---|---|---|
| 1 | −1; unary sign through `times` | Unsupported: `times` needs two inputs | `sign _4` |
| 2 | 36; unary square through `nand` | Unsupported: `nand` needs two inputs | `square 6` |
| 3 | Boolean true; binary NAND through `square` | Unsupported: `square` accepts one input | `1 nand 0` |
| 4a | 27; multiply 3 by square 3 | 27; the hook supplies both multiply inputs | No change |
| 4b | 18; multiply 2 by square 3 | 18; the hook supplies both multiply inputs | No change |
| 5 | 10; sign 3 plus square 3 | Unsupported: the fork's left branch calls `times` with one input | `(sign plus square) 3` |
| 6 | Boolean false; NAND of identity 1 and identity 1 | Unsupported: the fork's center calls `square` with two inputs | `(identity nand identity) 1` |

Card A needs no repairs for the six original items. In the final author-intent task, Card A produces `[-1, 0, 1]`, which fails the stated multiplication goal; Card B rejects the expression. Both cards can express the intended result `[-8, 0, 14]` as `2 times samples`. These are specification answers, not human observations. Every Card A prediction was also executed through the current CLI. Card B rejections and the proposed `sign` repairs remain specification-only because the proposed vocabulary is not implemented.
