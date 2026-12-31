# Four statistics without a new delimiter

For a fixed list of at least two equal-shaped, equal-typed results, use
a flat train with **append between arms and laminate at the last join**.
The forks group from the right. The last two arms create the leading
axis and each earlier arm prepends one item. For example, this native
verb returns the minimum, sum, maximum and sum of squares.

```text
(minimum insert) append sum append (maximum insert) laminate (sum of square)
```

For scalar 3 it gives `3 3 3 9`. For `2 3 4` it gives `2 9 4 29`. For
`2 3 reshape 1 2 3 4 5 6` it summarizes columns, preserving their axis.

```text
 1  2  3
 5  7  9
 4  5  6
17 29 45
```

## What does the spelling buy?

The native parser and evaluator accepted all five forms below. Source
length counts ASCII bytes for the verb, including the definition and
line break for the modifier. Node counts exclude the parser sentinel.

| Form | Bytes | Nodes | Depth |
| --- | ---: | ---: | ---: |
| Flat train above | 76 | 16 | 5 |
| Same train with native aliases `<./,+/,>./,:(+/@:*:)` | 20 | 16 | 5 |
| Two laminated pairs joined by append | 82 | 16 | 4 |
| Itemize each arm then append in a balanced tree | 134 | 24 | 5 |
| Authored modifier with one use | 106 | 16 | 5 |

If the first three statistics recur, an existing modifier names the
pattern and leaves the fourth statistic open. The second line alone
costs 22 bytes. A second use of that length brings the source total to
129 bytes including another newline, versus 153 for two 76-byte trains.
The caller still has to supply a compatible last arm.

```text
modifier report f is (minimum insert) append sum append (maximum insert) laminate f
(sum of square) report
```

A hypothetical introducer could save 13 bytes over the English train.

```text
collect (minimum insert) (sum) (maximum insert) (sum of square)
```

That 63-byte mockup has **no new semantics here**. The parser already
reads it as a verb capturing a session name. A rewrite would have to
resolve that collision. An expansion into the flat train still spends
the same joins and accepts the same fills. Fixed patterns already work.
A useful additional contract would reject incompatible arms explicitly,
as explored in [the assembly comparison](../assembly/README.md).

## How far can it expand?

A native parse sweep repeated `right`, `square`, `increment` in that
order for 2 through 25 arms. The applied sentence is `(verb) data`.
The last accepted application in each row also compiled and ran.

| Construction | Last verb | Last applied | Applied nodes | Depth | Next failure |
| --- | ---: | ---: | ---: | ---: | --- |
| Flat, laminate last | 17 | 16 | 48 | 16 | Nesting |
| Balanced, groups of two or three | 22 | 21 | 63 | 6 | Nodes |
| Balanced, itemize every arm | 13 | 12 | 60 | 6 | Nodes |

To balance, split the ordered arms in half until each group has two
or three arms. Form each small train as above, then append the groups.
Both this and the flat form use *n−1* joins. The balanced version reduces
depth without adding nodes. Extra work inside the arms can reach the
64-node, 16-level or 512-byte parser limits earlier. These are measured
bounds for this corpus, with no claim about speed or reader comprehension.

**Rebalancing can change the answer.** On scalar 3 the following first
train gives a vector of three atoms, `3 9 4`. The second gives shape
3×2 and atoms `0 0 0 0 9 4`. The empty first arm has a different shape
from the rest. A general rewrite cannot silently choose either grouping
for arbitrary branches.

```text
behead append right append square laminate increment
(behead laminate right) append (square laminate increment)
```

## Reproduce

From the planning worktree, supply a clone with Mojj commit
`a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e` and its installed Pixi default
environment.

```sh
bash research/fanout/run.sh /absolute/path/to/mojj
```

[The driver](run.sh) exports committed sources into a temporary directory.
[The checker](check.py) sends generated phrases through [the native parser](probe.mojo),
then generates a Mojo session probe and compares 44 Int results with
independent shapes and ordered atoms. The four inputs include a 2×0 matrix.
Checked on macOS with Mojo 1.1.0 (8189361e), `-O 1` and session phrase
optimization disabled. No frontend changes, optimizer check or UI trial.
