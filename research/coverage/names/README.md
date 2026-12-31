# Open one saved definition at a time

Adam's [expanded diagram](../SHOW.md) prints 84 calls, including six copies
of the diagram for `remember`. Keeping the author's direct references brings
the first view down to two calls. Choose a name to see what it does. Each
line uses `X` for the input to **that definition**. For example, the input
to `adam.move` is the output of `remember`.

```text
adam «move»(«remember»(X))
adam.move «append»(«minus»(«weights»(X), «step»(X)), «behead»(X))
adam.move.step «times»({0.01}, «direction»(X))
adam.remember «plus»(«retained»(X), «incoming»(X))
```

## When a name changes

Try these six assignments in order.

```text
rate is square
twin is square
pair is rate minus twin
alias is rate
rate is double
fresh is rate minus twin
```

The closed diagrams for `pair` and `fresh` look identical. The trial flags
direct references to earlier bindings. Opening one follows its saved link,
including through a bare alias.

```text
pair «minus»(«rate»(X), «twin»(X))  [earlier binding of rate]
pair.rate «square»(X)
pair.twin «square»(X)
alias «rate»(X)  [earlier binding of rate]
alias.rate «square»(X)
fresh «minus»(«rate»(X), «twin»(X))
fresh.rate «double»(X)
```

The first `rate` and `twin` have distinct identities despite matching bodies.
[Expanded source alone](../../provenance/) cannot recover that distinction.
A live inspector would need to record links when a definition succeeds.

## Replay

Run from the planning checkout with Mojj's existing Pixi environment.
Omit the paths after `../mojj` for the complete listing. Dots follow
references in this viewer only.

```sh
python3 -B research/coverage/names/trial.py ../mojj adam adam.move adam.move.step adam.remember pair pair.rate pair.twin alias alias.rate fresh fresh.rate
```

The trial asks the archived prompt at `a65aa6b5` to expand marked names,
substitutes their frozen bodies and checks the result byte for byte against
ordinary expansion. A temporary trace records the node returned at each
parenthesis reduction. Each reference uses its exact enclosing span or the
root for a bare alias. The trial checks reachability, source, root position
and subtree shape before giving that node a name in a display copy.

The trace left the viewer's parse records unchanged for 16 Adam definitions
and six controls. All 15 direct references in Adam linked. The viewer still
declined `constantRows` at `INSERT`. This checks monadic diagrams for these
ASCII verb definitions. It skips evaluation, live sessions, modifiers,
modules, failed assignments and any claim about computation sharing.
