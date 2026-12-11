# Guarded square-root replacement

This bounded experiment addresses “When to transform an expression” in
`origin/project-planning:plans/polynomial-phrases.md`. It tests whether
`sqrt of square` can be replaced by `identity`. It adds no rewrite to Mojj.

Run from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src -I python tests/trials/guarded-square-root/trial.mojo
pixi run mojo run -I src -I python tests/trials/guarded-square-root/trial.mojo
```

## What exact means here

For real numbers, `sqrt(x²) = |x|`, hence replacement by `x` requires
`x >= 0`. Float64 evaluation instead rounds the product before taking its
square root. The contract tested here preserves the result's shape, dtype and
every non-NaN bit, including zero's sign, or the original diagnostic. For NaNs,
cross-kernel comparisons assert only NaN classification; the table records
source and identity bits without promising payload, sign or signaling preservation.

The trial compares these existing entry points:

- Compiled `jj.Expr["sqrt of square"].apply` and `.monad`.
- Compiled `jj.Expr["numpy.sqrt of numpy.square"].monad` on Float64 inputs.
- Runtime `prepare_phrase("numpy.sqrt numpy.square x")`, followed by the native
  `run_array` evaluator, on rank-zero, rank-one and rank-two Float64 inputs.
  A fixture-only adapter checks the emitted instruction layout and binds its
  sole name `x` to input index zero, following `python/src/mojj/_arrays.py:bind`.
  It preserves both emitted unary instructions; it does not hand-code the
  arithmetic. This checks the native preparation/execution backend used by
  Python, not the Python wrapper, public C ABI or an installed package.
- Runtime preparation of the exact verb `sqrt of square`: syntax is accepted,
  but the verb emitter rejects `sqrt` as an unsupported monad. The diagnostic
  is asserted and recorded; that verb cannot be reused through this entry point.

The scientific spelling is compared only for Float64. It is not assumed to
have the integer overflow or domain-error contract of `sqrt of square`.

## One sufficient domain

Use only Float64 `+0`, or positive powers of two `2^k` with integer
`-511 <= k <= 511`. A Float64 noun qualifies if every atom qualifies; empty
Float64 nouns qualify vacuously. The bit guard rejects `-0`, all other
mantissas, negative numbers, subnormals, out-of-range powers, infinities and
NaNs. It also rejects Int and Bool nouns, regardless of their numeric values.

Under binary64 round-to-nearest with ordinary multiplication and correctly
rounded square root, this domain has a short sufficient argument:

1. A permitted nonzero input has exactly the value `2^k`.
2. Its exact square `2^(2k)` has exponent between `-1022` and `1022`.
   It is normal, finite and exactly representable, so multiplication does not
   round, underflow or overflow.
3. Its exact positive square root is the representable input itself.
   Correct rounding therefore returns that input exactly.
4. `+0 * +0` and its square root are both `+0`.

The check enumerates **all 1,024 atoms** in this deliberately narrow domain,
compares every nonzero member through compiled scalar evaluation, and compares
all members through compiled and runtime array evaluation as `[1024]` and
`[32,32]`. This is exhaustive evidence for these members on the tested host,
alongside the binary64 argument above. It is not a machine-checked general
proof, a maximal domain, or evidence that nonnegative Float64 values in general
are safe. Many excluded inputs, such as `1.5`, `3`, `2^-537` and `2^-512`, also
round-trip exactly; controls assert that exclusion does not imply inequality.

## Discriminating controls

Twenty-four scalar cases cover ordinary fractions and integers, negative
values, both zeros, minimum subnormal/normal values, rounded subnormal
products, underflow, both domain endpoints, overflow, maximum finite value,
both infinities, signed quiet NaNs and a signaling NaN. The same inputs are
checked as a vector and a `[4,6]` matrix. An empty `[0,2]` Float64 noun checks
shape and dtype when there are no atoms.

Explicitly asserted invalid replacements include:

| Proposed justification | Counterexample |
| --- | --- |
| Identity for arbitrary real input | `-2` gives `+2`. |
| Float64 `x >= 0` | `-0` gives `+0`; numeric equality alone misses the change. |
| Positive finite Float64 | Minimum subnormal and `2^-538` square to zero; `2^512` squares to infinity. |
| Use `abs(x)` instead | Sign is repaired, but the same underflow/overflow remains; `(1.5 * 2^-537)²` rounds to a different subnormal before the root. |
| A nonnegative integer value is enough | An Int `3` or Bool `True` becomes Float64 under the source, while identity preserves its original dtype. |
| Ignore integer intermediates | Int `3037000500` raises a checked square-overflow error; identity returns it successfully. |

Infinity/NaN cases record observed kernel results and classification rather
than extending the real-number argument to non-real inputs. Floating-point
exception flags, traps and signaling-NaN side effects are outside this trial's
observed-value contract.

## Caller choice

`PreparedPowers` represents a caller that selects the identity expression at
preparation because it requires the power domain. Its `.monad` validates each
new binding and rejects values outside that contract before using identity.
Preparation cannot establish facts about unknown future data; omitting this
check would require an independently established invariant and stable bindings.

`runtime_choice` instead checks the current noun, chooses identity only when
all atoms qualify, and otherwise evaluates the original compiled phrase. The
tests compare both choices with the source, including out-of-domain rejection,
mixed arrays, dtype changes and the checked integer-overflow fallback. Neither
choice changes an authored tree or teaches the public parser a new rule.

## Recorded checks

On December 11, 2026 (UTC), both commands above exited **0** on Darwin arm64
with the pinned **Mojo 1.1.0 (8189361e)** toolchain. The repository baseline was
`afd9e03cf74740cc17a3af3b4979977a62f4e2cb`; all additions are in this trial directory.
The tested `trial.mojo` SHA-256 is
`d6a215c20c2ba4e5faa3fd72d453604c8f5e745a42c6807c4dc1e9550790cd88`.

- [Separate-contraction check](check-contract-off.txt): full command, warnings,
  runtime diagnostic, 24 unique case rows and four passing summaries.
- [Default-mode check](check-default.txt): the same checks; its normalized
  native output is byte-for-byte identical.

An integrated replay with contraction disabled on the same core sources reproduced all 24 case rows and four passing summaries. Independent rational arithmetic confirmed that all 1,023 allowed nonzero squares are finite, normal and exactly representable.

Only the checkout prefix was removed from compiler diagnostics in these logs;
their remaining paths are repository-relative. Both final runs emitted three
unreachable-code warnings in the existing `Expr` facade (`strings.mojo` lines
392, 402 and 405). Their cause was not investigated; neither final run had a
compile or execution error.

Confidence is high for this finite domain and tested toolchain, based on its
complete enumeration, entry-point comparisons and exact-representability
argument. A different floating-point contract or a failing native check on
another toolchain would require revisiting that conclusion.

No timing was performed. The guard and copies have costs; this experiment makes
no performance or automatic-optimization claim. Build time, preparation
latency, tree size, Python installation, broader domains, other toolchains and
other machines are unmeasured. Broad test, demo and package builds are excluded
because only this isolated trial changes.
