# Try a Poem phrase

From the planning worktree, with sibling Mojj and Moxi checkouts and the
existing Mojj Pixi environment, run any of these commands. Quote each
one-line verb separately to share one temporary build. Options apply to
each phrase independently.

```sh
python3 -B research/try-math/run.py ../mojj ../moxi \
  '(square of sin) derivative' 'square derivative of sin' 'square of sin derivative'

python3 -B research/try-math/run.py ../mojj ../moxi identity \
  --integrate 2 --through '6 42 19' --at 3

python3 -B research/try-math/run.py ../mojj ../moxi \
  '(square minus identity) plus (4 bind times)' --integrate 1 --through '0 1/2' --at 2
```

The first comparison generates `((2 * sin(x)) * cos(x))`, `(2 * sin(x))`
and `cos(x)^2`. The authored view keeps the derivative attached to the
operand that Mojj chose. Both views normalize spelling and grouping.

The second example asks for a second integral with p(6) = 42 and p′(6) = 19.

```text
phrase      'identity'
authored    x
generated   x
family      x^3/6 + C1*x + C2
member      x^3/6 + x
p(3) = 15/2
```

Omit `--through` and `--at` to leave the constants open. For one to three
integrations, give a point followed by one value per integration in order
of increasing derivative. Use signed integers or fractions with positive
denominators. The third example yields `p(2) = 55/6`.

## Boundaries to try

```sh
python3 -B research/try-math/run.py ../mojj ../moxi \
  'square of _2:' '1.5 plus square' '1 2 plus square' 42 saved_curve 'square of'
python3 -B research/try-math/run.py ../mojj ../moxi double 'identity plus identity' --integrate 1
```

Both commands exit nonzero and keep trying later phrases. The first prints
`(-2)^2` and rejects the real literal, vector, noun, unknown name and incomplete
phrase. Scalar 0 and 1 display numerically, including when Mojj tags them
as booleans. The second displays `double` but its extraction fails. Only the
separately supplied `identity plus identity` yields `x^2 + C`.

[run.py](run.py) uses the [notation probe](../notation/trial.py) and its
pinned Mojj and Moxi sources. Each view must round-trip through Moxi as text.
[select_member.mojo](select_member.mojo) passes the original phrase to the
[family demo](../family-demo/README.md) for polynomial extraction. Both Mojj
pins have the same `src/mojj` Git tree. Input travels as arguments. The build
uses `--frozen --no-install`. There is no saved session or new Poem syntax.
Only phrases covered by the renderer can reach selection. Degree, depth and
[checked rational arithmetic](../native-families/README.md) limits still apply.
