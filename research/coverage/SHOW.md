# Try a call diagram

From the planning checkout, give each verb its own quoted argument.
The first command needs only the existing Mojj Pixi environment.

```sh
python3 -B research/coverage/show.py ../mojj 'minus square' 'times reflex'
python3 -B research/coverage/show.py ../mojj --example adam --expanded corrected
python3 -B research/coverage/show.py ../mojj --example neighbor-measures --expanded journey
python3 -B research/coverage/show.py ../mojj 'sum of abs of (behead minus curtail)'
```

Each invocation compiles one small parser from archived Mojj `a65aa6b5` in
a temporary directory. The parser reads the verbs as text. It never
evaluates them. `X` stands for the entire input, braces quote a literal,
and `«word»(left, right)` preserves argument order. **Nested** diagrams
show calls within calls. **Wiring** shows a fixed or repeated argument.
**Opaque** names only one operation. A diagram describes one-argument
use, so `plus table` and `plus insert` both display `«insert[plus]»(X)`.
Keep the heading for the author's spelling.

## Where names help

The second command gives three views of the same definition.

```text
corrected is moments divide (complement of powers)
  resolved (3 4 bind gather) divide (complement of (1 2 bind gather))
  nested «divide»(«gather»({3 4}, X), «complement»(«gather»({1 2}, X)))
```

The diagram shows exactly which rows go into the numerator and denominator.
The names explain why the two groups differ. Keep both. For larger examples
keep references to saved definitions and let the reader open one at a time.
Adam's `remember` has a 22-byte right side, `retained plus incoming`, and a
183-byte diagram. The body's expansion by itself doesn't recover the names.

The third command deliberately fails to draw `journey`. Its resolved source is

```text
modifier betweenNeighbors f is behead f curtail
sum of abs of (minus betweenNeighbors)
```

In `steps`, the modifier's `behead` and `curtail` have positions but lack
matching token ends in this probe. The printer stops at `DROP`, the node
for `behead`. The fourth command spells out the fork and yields
`«sum»(«abs»(«minus»(«behead»(X), «curtail»(X))))`. Saving the token spans
of the modifier body would address this gap. Raising display limits alone
would leave it in place. A [separate trial](spans/README.md)
recovers the three modifier examples and five definitions in Adam.
Try [`--trial`](COMBINED.md) to see them here along with ranked verbs.

## What was checked

With no names after `--example NAME`, the viewer shows all reviewed
definitions from that file. The counts below cover these prefixes only.

| NAME | Definitions | Nested or wiring | Opaque | Declined |
| --- | ---: | ---: | ---: | ---: |
| adam | 16 | 8 | 2 | 6 |
| neighbor-measures | 3 | 0 | 0 | 3 |
| layers | 3 | 0 | 1 | 2 |
| measures | 9 | 8 | 1 | 0 |

Adam's `scale` introduces a constant fork arm (`1e_8`). That unsupported
node stops five diagrams, including `adam` itself, whose 16-byte right side
expands to 298 bytes and 53 nodes. Both fit the parser. The sixth decline
is `constantRows`, a table of a ranked verb. Rank also stops two definitions
in the XOR layers example. No numerical behavior was checked here.

The fixture reader uses the pinned prompt's verb expansion and modifier
helpers on known definition prefixes, ending before the data in Adam and
neighbor-measures. It has no live session, noun bindings, shadowing or
module loader. Outside these examples, supply a closed verb on one printable
ASCII line of at most 512 bytes. Unknown words, malformed input, nouns,
unsupported structures and limits give a diagnostic and exit status 1
after the remaining phrases. See [coverage](README.md) for the rendering
rules and [replay](REPLAY.md) for the separate native sample.
