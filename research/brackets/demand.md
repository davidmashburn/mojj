# Who would use a rectangular literal?

**The clearest case is checking rows during editing.** Five of the eleven
example files write a total of ten matrices as numeric reshapes. The two
larger watershed examples already put extra spaces between rows. Removing
a cell there leaves a valid reshape that cycles the data. Deleting the footprint's
center zero gives a final row of `1 0 0` instead of `0 1 0` under that
rule. The adapter rejects `;[[0,1,0],[1,1],[0,1,0]]`. It accepts a
missing whole row as a 2 × 3 matrix, since it infers the dimensions.

## Two example inputs

These are alternate right sides, in order, for `footprint` in
`examples/algorithms/footprint-watershed.mojj:4` and `inputs` in
`examples/algorithms/xor/xor.mojj:3`. Each block shows the original,
an expression using existing joins and the [experimental](README.md)
integer literal. The CLI gave the same Boolean shapes and atoms for each reshape and
join on the development checkout at a65aa6b5 with local edits. Deleting
the center cell from the second strand of the footprint join gave a
padded middle row of `1 1 0`. The literal adapter reproduced the two
original shapes and atom sequences by lowering to reshape.

```text
3 3 reshape 0 1 0  1 0 1  0 1 0
0 1 0 , (1 0 1 ,: 0 1 0)
;[[0,1,0],[1,0,1],[0,1,0]]
```

```text
4 2 reshape 0 0 0 1 1 0 1 1
(0 0 ,: 0 1) , (1 0 ,: 1 1)
;[[0,0],[0,1],[1,0],[1,1]]
```

Laminate (`,:`) stacks two rows. Append (`,`) joins the resulting
tables or prepends a row. Chaining laminate alone would introduce
another axis. Append can pad short rows. See `docs/PRIMITIVE-BASIS.md`
lines 449–457 and `src/mojj/arrays.mojo` lines 85–94 and 435–520.
The three right sides take 31, 24 and 26 characters for the footprint
and 27, 27 and 26 for XOR. Length gives no decisive reason to change
the grammar. The literal treats each row alike and can enforce equal
width. Those advantages do not require bare brackets.

## Count sites separately from distinct data

[The scan](demand.py) finds 1,059 occurrences of the word `reshape`
and zero `$` in 147 tracked .mojj files at `a65aa6b5`. Of these, **630**
in 102 files directly pair a nonnegative integer shape with a complete
numeric scalar or strand. The other 429 include computed shapes, computed
data such as `iota` and `equal`, and uses of the verb in definitions.

| Direct numeric case | Sites | What the shape contributes |
| --- | ---: | --- |
| Zero cells | 277 | Empty axes and a typed seed, e.g. `0 3 reshape 0.0` |
| Repeated scalar | 36 | Fill without listing every cell |
| Repeated shorter strand | 22 | Cycle without expanding the pattern |
| Extra data discarded on a nonempty shape | 0 | |
| Exact rank 1 | 27 | Always a singleton vector |
| Exact rank 2 | 233 | Visible rows could replace the shape |
| Exact ranks 3 and 4 | 34 and 1 | Would require deeper nesting than the adapter supports |

The 268 exact sites of rank two or more cover 180 distinct shape and
data pairs in 80 files. Whitespace differences are ignored and numeric
spellings retained. This counts candidates, not measured preferences.

* **Examples** account for ten sites and eight distinct pairs. The
  surface and marker matrices repeat across the two larger watershed
  files. Two one-row matrices in `watershed.mojj` leave six distinct
  pairs with both dimensions greater than one. The adapter reproduces
  eight of the ten sites, including the two one-row cases. The weight
  matrices in `neural_step.mojj:4` and `xor/xor.mojj:4` include decimals.
* **Tests** account for 258 sites. Of these, 252 belong to
  `tests/trials/primitive-basis/`, led by `flood-row.mojj` (34),
  `rot90-count.mojj` (16) and `take-along-rows.mojj` (16). Of 223
  exact test matrices, 174 have both dimensions greater than one.
  The bounded adapter reproduces 138 of the 223. Trial inputs and
  expected results are both counted. Replacing a test of reshape itself
  could erase coverage.

## Compatibility outside .mojj files

Across 535 regular tracked .mojo files (two symlinks skipped), 18 of
2,073 directly quoted first arguments to `Expr` contain a bracket.
Those 18 hits span nine distinct strings and eight files under `tests/`.
Examples include the convolution in `tests/test_optimizer.mojo:203`,
cap in `tests/test_strings.mojo:42` and the bracket primitives on
lines 310–311. Separately, `check_owned_identity` passes three such
strings to `Expr[source]` on lines 224, 225 and 229 of the latter file.
None of the 21 hits has an opening bracket followed after optional
whitespace by a digit, sign (`_` or `-`), another opener or a closer.
These are uses of existing symbols. They do not demonstrate breakage
from a narrower literal rule. The [native probes](readings.txt)
demonstrate that such collisions are nevertheless possible.

## Replay

```sh
python3 -B research/brackets/demand.py "$MOJJ"
```

Add `--list` for paths, line numbers and inputs. The script reads the
same pinned Git revision as [check.py](check.py) in memory. It compares
the adapter's lowering of compact JSON matrices to the original tokens,
without compiling or evaluating. Direct sites end at a closing parenthesis
or line end. A separate token scan splitting at parentheses and whitespace
reproduced all category counts. The Mojo scan checks only bracket
characters inside double-quoted, single-line arguments, excluding host
subscripts, assembled expressions and other call sites except the one
named helper. This is a lexical inventory, with no claim about untracked
programs, relative readability or frequency in user sessions.
