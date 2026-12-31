# Recovering the eight missing diagrams

**Keep the modifier token spans and handle literal fork arms.** Both
changes fit the current display limits. Keep saved names visible, with
expansion on demand. Adam's `move of remember` expands into 84 calls
(1,364 UTF-8 bytes) with six copies of the diagram for `remember`.
The smaller definitions make useful reading on their own.

```text
steps is minus betweenNeighbors
«minus»(«behead»(X), «curtail»(X))

scale is 1e_8 plus (sqrt of tail)
«plus»({1e_8}, «sqrt»(«tail»(X)))
```

| Same 31 definitions as [the viewer](../SHOW.md) | Nested or wiring | Opaque | Declined |
| --- | ---: | ---: | ---: |
| Current viewer | 16 | 4 | 11 |
| Modifier spans | 19 | 4 | 8 |
| Literal fork arms | 21 | 4 | 6 |
| Both | 24 | 4 | 3 |

1. In the temporary native parser, trace the modifier body and keep its
   tokens on the template. During `instantiate`, use the existing node
   map to transfer token ends only when the kind and position agree.
   Skip the formal parameter and derivative substitutions. This recovers
   `steps`, `journey` and `area`. The experiment copies a token list per
   traced declaration. A production trace could retain just the links.
2. If the fork's left child is an unspelled `CONSTANT` wrapping a directly
   tokenized literal at the same position, show `middle({literal}, right(X))`.
   The trial adapts a display copy to the existing binding and composition
   printer. This recovers `scale`, `direction`, `step`, `move` and `adam`.
   Explicit `1e_8:` keeps its own call. A computed noun such as
   `(1 plus 2) plus identity` stays unsupported.

`constantRows`, `affine` and `dense` still require table or rank handling.
Across the 31 definitions and seven controls, both parser builds agreed on
root, exported node fields and error text. Existing token links survived.
Controls include two uses of a template with distinct operands, repeated
parameters, signed zero and an invalid capture. Removing the new link for
`behead` or the literal link for `scale` restores the original refusal.

Run `python3 -B research/coverage/spans/trial.py ../mojj` from the planning
checkout. It builds two temporary probes from Mojj `a65aa6b5` with the
existing Pixi environment. The viewer and production sources are unchanged.
This checks syntax and displays only. No runtime equivalence, performance
or measured reader preference follows from these counts.
