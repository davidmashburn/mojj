# Try rank, modifier spans and literal fork arms together

From the planning checkout, add `--trial` to the [viewer](SHOW.md).
Each command builds one temporary parser from archived Mojj `a65aa6b5`
using the existing Pixi environment.

```sh
python3 -B research/coverage/show.py ../mojj --trial --example layers --expanded affine
python3 -B research/coverage/show.py ../mojj --trial --example neighbor-measures journey
python3 -B research/coverage/show.py ../mojj --trial --example adam scale
python3 -B research/coverage/show.py ../mojj --trial 'modifier offset f is (_0.0 f identity) rank 0
plus offset'
```

Keep the newline in the last quoted argument. The trial accepts one
optional modifier declaration before a closed verb, up to 512 bytes
total, with printable ASCII on each line. Each argument stands alone.

```text
modifier offset f is (_0.0 f identity) rank 0
plus offset
  ranked rank{0}[M=0](X){y7 → «plus»({_0.0}, «identity»(y7))}
```

Here `plus` supplies the modifier’s verb. Inside the rank scope, its left
argument is literal negative zero and its right argument is the identity
of the current cell. The braces after `rank` preserve the full rank vector.
The brackets mark the active monadic or dyadic slots. The trailing digit
in `y7` identifies a local binding and says nothing about the cell’s rank.
For example, this view of `affine` uses the second slot for a monad.

```text
rank{1 2}[M=2](X){y13 → «dot»(«append»(«left»(y13), {1.0}), «right»(y13))}
```

## What survived integration?

| Same 31 saved definitions | Nested | Fixed or repeated argument | Ranked | Opaque | Declined |
| --- | ---: | ---: | ---: | ---: | ---: |
| Default | 11 | 5 | 0 | 4 | 11 |
| With `--trial` | 19 | 5 | 2 | 4 | 1 |

All 20 existing displays stayed identical. The [modifier and literal
changes](spans/README.md) still recover three neighbor definitions and
five in Adam. [Rank](rank/README.md) adds `affine` and `dense`.
Adam’s `constantRows` remains unsupported. Its `table` takes a ranked
verb, while the viewer only labels `insert` or `table` with a single-token
operand. Computed noun arms also remain unsupported.

Run `python3 -B research/coverage/combined.py ../mojj` to compare both
parser builds on 31 definitions, ten rank controls, seven modifier and
literal controls, and the two-line example. Root, exported node fields
and errors agreed on all 49 inputs. Existing token links survived.
A mixed CLI run rejected an invalid capture, a noun, unexpected extra
lines and a ranked computed arm, then showed the next valid verb and
exited with status 1. The viewer parses only. These checks establish
display coverage and refusal behavior, without testing numerical results
or how readily readers understand the diagrams.
