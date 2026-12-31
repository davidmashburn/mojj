# Can the inspector say “each atom”?

Try hiding the parser's local node number and active slot for a monad
with a single rank of zero acting directly on X. Here the brackets
delimit the inner scope in the display. They are never Poem input.

```text
(right laminate square) rank 0
  each atom t in X → laminate(right(t), square(t))

right laminate square rank 0
  laminate(right(X), [each atom t in X → square(t)])
```

On the vector 2 3 5, the first result has three rows of two, starting
with 2 4. The second has two rows of three, starting with 2 3 5.
Each occurrence of t belongs to its own “each atom” clause. The second
view keeps the left arm outside that clause.

From the planning checkout run
`python3 -B research/coverage/rank/plain/trial.py ../mojj` with the
existing Mojj Pixi environment. The [trial](trial.py) shortens four
[rank diagrams](../README.md), including one with two independent
clauses. The [decoder](../REPLAY.md) recovered the same four verbs
from the short and full displays. Each short display survived native
reparsing. Original and recovered verbs agreed on shape and values
on that one Float64 input. Two invalid references failed decoding.

The trial recognizes only four operation names. Seven controls retain
the detailed trace, including nesting, a rank vector, a dyad and a
computed input. The text substitutions test the idea on generated
diagrams. An actual printer should emit either view from the same
scoped tree. The [reader pilot](../../../reader/README.md) uses the
detailed trace. Whether the shorter form helps readers is still open.
