# Let the polynomial extractor recognize monadic double

**Recommend a rule in `_Expansion.monad`.** Reserve one output vector,
then add each coefficient to itself with the existing checked addition.
If the computation succeeds, doubling preserves canonical zero and cannot
turn a nonzero leading integer into zero. The [seven-line patch](extract.patch)
keeps source text, error offsets and allocation checks. It applies only to
the temporary archive used by this trial.

Mojj already defines [double as plus reflex](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/src/mojj/_recipes.mojo#L187-L194).
A user can write `plus reflex` today. It needs four coefficient slots for the
bare verb, just like the patched `double`. The fork `identity plus identity`
exceeds four. Replacing source text would lose the original spelling and
could shift later errors. Reusing `Expr["double"].describe()` just returns
`double`. The parser already distinguishes the call that matters. Monadic
`+:` doubles, while dyadic `+:` and `nor` mean Boolean NOR and stay outside
the polynomial subset.

## Replay

From the planning tree with Mojj at `../mojj` and its environment installed,
run the first command for native checks or the second to include Lean.

```sh
python3 -B research/double/run.py ../mojj
python3 -B research/double/run.py ../mojj \
  --lean-bin "$HOME/.elan/toolchains/leanprover--lean4---v4.36.0/bin"
```

The [runner](run.py) archives Mojj commit `a65aa6b`, checks both Pixi files
against the checkout and uses its existing environment with installation
disabled. It applies patches in scratch space. The optional proof uses a
local Lean 4.36.0 toolchain and the pilot's hash checks on the patched files.

## What passed

* The [probe](probe.mojo) ran the archived polynomial regression suite.
  `double of square` gave 2x² and `square of double` gave 4x². Integrating
  `double` through (3, 11) gave x² + 2 and p(5) = 27. Calling
  `.derivative()` on the extracted polynomial gave [2]. Ordinary evaluation
  of `double derivative` gave 2, but extracting that derivative phrase still
  failed at byte 7. Supporting derivative nodes is a separate decision.
* Integer doubling succeeded at −2⁶² and 2⁶² − 1 and rejected both adjacent
  out-of-range inputs. At x = 2⁵³, the phrase for 2((x + 1)² − x²) gave
  0 in ordinary Float64 evaluation, 36028797018963968 by Float64 Horner
  and 36028797018963970 by checked integer Horner. Keep extraction explicit.
* The [proof patch](correspondence.patch) gives the authored noun tree its
  own unary tag and interprets it as self-addition. Lean checked all 13
  exported pairs, including `double x`, `+: (x + 1)` and
  `double (square (x + 1))`. All ten negative controls were rejected.
  A separate induction proved that doubling coefficients doubles the value
  for every integer input and every integer coefficient list. It used
  `propext` and `Quot.sound`. The pair checks also used `Classical.choice`.
  Neither proof verifies the native parser, verb trees or machine arithmetic.
