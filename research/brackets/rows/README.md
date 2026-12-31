# Rows made of Poem strands

**One short separator buys visible, checked rows.** The adapter recognizes
a whole line starting with `;[` and ending with `]`. It splits on
semicolons, checks nonempty rows of equal width and emits one reshape
of the original numeric tokens. All ten [example matrices](../demand.md)
round-trip this way. Poem still decides the type of the full strand.
The [native displays](native.txt) include boolean footprints and floating
weights. No grammar change was made.

| Example | Existing phrase | Row experiment | Introduced JSON comparison |
| --- | --- | --- | --- |
| Watershed footprint | `3 3 reshape 0 1 0  1 0 1  0 1 0` | `;[0 1 0; 1 0 1; 0 1 0]` | `;[[0,1,0],[1,0,1],[0,1,0]]` |
| Neural step | `2 3 reshape 1 _1 0.5 0 0.25 0.5` | `;[1 _1 0.5; 0 0.25 0.5]` | `;[[1,-1,0.5],[0,0.25,0.5]]` |
| XOR hidden weights | `3 2 reshape 10.0 10 10 10 _5 _15` | `;[10.0 10; 10 10; _5 _15]` | `;[[10.0,10],[10,10],[-5,-15]]` |

The JSON column measures a possible extension. The [earlier adapter](../check.py)
excludes decimals. Here the JSON comparison changes underscore signs to
minus and checks JSON syntax only. The row spelling retains underscore
signs, exponents, signed zero and decimal points without parsing values
in Python. It also keeps commas out of the proposal.

## Size and editing

Total characters across ten right sides, counting repeated sites and
excluding names and assignments, are **375** as written, **301** with
normalized spaces and `$`, **291** with a space after each row separator,
and **331** with compact introduced JSON. Removing spaces around `$`
and after row separators gives **281** and **271** respectively. That
leaves one character per example on average between the compact forms.
This corpus offers little evidence for a change on brevity alone.

* Native `2 2 reshape 1 2 3` cycles the first atom. A fifth atom is
  discarded. The adapter rejects `;[1 2; 3]` and empty rows.
* Deleting each internal semicolon separately while keeping its space
  produced 19 width errors in 20 trials. In `neural_step.mojj:4` the
  two rows silently became one row of six. With tight separators, edits
  can also merge numbers, e.g. `;[1 2;3 4]` becomes `;[1 23 4]`.
  JSON rejected all 20 corresponding deletions of the comma between
  row arrays. Either inferred form can lose a whole row undetected.
* This trial always makes a matrix. `;[7]` gives shape 1 × 1, while
  the earlier JSON trial gives a vector of length one. If pursuing
  this design, **require at least two rows** and keep explicit reshape
  for one-row matrices. That would cover eight of ten examples, reject
  the two-row collapse and remove the singleton overlap. The measured
  adapter deliberately accepts one row to expose that tradeoff.
* Keep the introducer. Native `[1 2] 9` returns 9. Both `;[1 2; 3 4]`
  and `[1 2; 3 4]` fail at the first semicolon today. Bare brackets,
  verb members, higher ranks and empty axes need no new reading here.

## Replay

From the planning tree, with `MOJJ` pointing to the implementation checkout,
run the first command for the Python checks. The second also uses its
existing Pixi environment and compares the complete pinned native transcript.

```sh
python3 -B research/brackets/rows/compare.py "$MOJJ"
python3 -B research/brackets/rows/compare.py "$MOJJ" --native
```

[compare.py](compare.py) uses the same Git revision as the parent scan
(`a65aa6b5`). It compiles archived sources in a temporary directory.
For each of eight distinct matrices it evaluates the lowered sentence
and the tight `$` spelling in session mode with optimization disabled.
Source-token equality ignores spacing. Numeric range errors still come
from the native scanner, so the byte offset for `1e309` refers to the
lowered string. The adapter only screens numeric token shapes. It
doesn't implement parser integration, source maps, expression members,
or a test of how easily people read or edit these forms.
