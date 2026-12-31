# Does seeing the calls or the math help readers predict a result?

Give each reader **only [A](A.md) or [B](B.md)**. Keep this page separate.
Both forms supply the rules and the same six phrases, inputs and choices.
Each adds three lines from the inspector. No readers have been tested.

## Run the pilot

Pair readers with similar familiarity with array languages and derivatives.
Flip a coin within each pair to assign A to one reader and B to the other.
Use the same introduction for both. “Read the rules first. Work down the
sheet once, without running the phrases. An extra line shows the same
phrase in another notation. Give one letter or ? before moving on.”
Cover later items until needed. Give no hints or feedback between items.
Record the form and six responses. Flag any item the reader already knew.

## Key

“View” names the form with the extra line. The other form has source alone.

| Item | View | Answer | Calculation | Other choices |
| --- | --- | --- | --- | --- |
| 1 | A | b | Stack per number. Rows are [4 2], [9 3], [25 5]. | a stacks whole vectors, c swaps arms |
| 2 | B | a | Differentiate (t²)² = t⁴. At 3, 4 × 3³ = 108. | b differentiates only the inner square, c only the outer |
| 3 | A | a | 3 − (2 × 3)² = −33 | b reverses subtraction, c reverses composition |
| 4 | B | c | Only square runs per number. Stack [3 4 5] over [9 16 25]. | a ranks the whole fork, b swaps arms |
| 5 | A | c | Square the slope at 4. (2 × 4)² = 64. | a differentiates only the outer square, b the whole composition |
| 6 | B | b | 4 − 2 × 4² = −28 | a reverses composition, c reverses subtraction |

Score one for a correct choice and zero otherwise. Count unsure and blank
responses separately. For each item, report correct / assigned in each
condition and the counts for each distractor. Compare **the same item**
across forms. A reader’s two rank questions differ in scope and difficulty.
Keep previously seen items flagged and repeat the comparison without them.

Use items 1–3 as the first encounter with each operation. Report 4–6
separately because seeing an earlier view could teach the rule. For each
pair of readers, note when only the reader with the view was correct and
when only the reader without it was correct. A recurring wrong choice with
the view points to a specific display to revisit. A choice alone cannot
establish why it was made. This pilot tests prediction with supplied rules.
It cannot establish preference, speed or general readability.

## Reproduce the extra lines

Run from this checkout with the existing Mojj Pixi environment. Copy the
expression after `ranked` or `nested` from the [call viewer](../coverage/COMBINED.md)
and after `authored` from the [math viewer](../try-math/README.md).
Keep the generated derivatives off the forms.

```sh
python3 -B research/coverage/show.py ../mojj --trial \
  '(square laminate right) rank 0' 'right laminate square rank 0' \
  'minus (square of double)' 'minus (double of square)'
python3 -B research/try-math/run.py ../mojj --ascii-only \
  '(square of square) derivative' 'square of square derivative'
```

The viewers use Mojj `a65aa6b5` and `48e4c5be` respectively, with identical
`src/mojj` trees. The [native rank controls](../coverage/rank/REPLAY.md)
check the two scopes with related inputs. For the hooks, see
`git -C ../mojj show a65aa6b5:src/mojj/verbs.mojo` under `Hook.monad` and
`ComposeAll.monad`. The generated derivatives are `((2 * x^2) * (2 * x))` and
`(2 * x)^2`. The key uses independent arithmetic. These commands inspect
phrases and do not evaluate the six inputs or validate Moxi.

## Check all six predictions in Mojj

The archived `a65aa6b5` prompt ran [check.mojj](check.mojj) in item order.
Each line wraps the whole verb before supplying the input. The literals
use Float64, including the numbers shown without decimal points on the
forms. Both shapes, all array entries and all four scalar results agreed
with the key. The prompt printed the arrays in row order.

```text
shape [3, 2] [4.0, 2.0, 9.0, 3.0, 25.0, 5.0]
108.0
-33.0
shape [2, 3] [3.0, 4.0, 5.0, 9.0, 16.0, 25.0]
64.0
-28.0
```

From this checkout, reuse the existing environment without installing
packages or updating the lockfile. The temporary archive is removed on exit.

```sh
python3 -B - <<'PY'
import os, pathlib, subprocess, tempfile
repo = pathlib.Path("../mojj").resolve()
with tempfile.TemporaryDirectory() as tmp:
    root = pathlib.Path(tmp)
    archive = subprocess.check_output(["git", "archive", "a65aa6b5", "bin", "src",
                                       "pixi.toml", "pixi.lock"], cwd=repo)
    subprocess.run(["tar", "-x", "-C", tmp], input=archive, check=True)
    (root / ".pixi").symlink_to(repo / ".pixi")
    subprocess.run(["python3", "-B", root / "bin/mojj", "run", "research/reader/check.mojj"],
                   env=dict(os.environ, PIXI_FROZEN="true", PIXI_NO_INSTALL="true"), check=True)
PY
```
