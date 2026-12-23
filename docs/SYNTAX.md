# Compiled J phrases

`Expr[source: StringLiteral]` parses a bounded J subset at compile time. English
words and J symbols can select different argument counts. The compiled expression
takes `Noun` values at runtime. The [Python interface](../python/README.md)
also supports preparing a bounded subset of phrases at runtime.

## Trains and composition

Bare verb sequences form J trains. Use `of` or `@:` for composition.

| Phrase | At 3 | Structure |
| --- | --- | --- |
| <code data-mojj><strong>minus</strong> <strong>square</strong></code> / <code data-mojj><strong>-</strong> <strong>&#42;:</strong></code> | -6 | Hook: `y - square(y)` |
| <code data-mojj><strong>minus</strong> <ins>of</ins> <strong>square</strong></code> / <code data-mojj><strong>-</strong> <ins>@:</ins> <strong>&#42;:</strong></code> | -9 | Composition: `-square(y)` |
| <code data-mojj><strong>square</strong> <strong>plus</strong> <strong>double</strong></code> / <code data-mojj><strong>&#42;:</strong> <strong>+</strong> <strong>+:</strong></code> | 15 | Fork: `square(y) + double(y)` |

RMS is `sqrt of mean of square`. `sqrt mean square` is a fork whose middle
verb applies mean dyadically. This has different domain and shape requirements.

A single input can supply both arguments of a multiplication. At 3,
`(times reflex) 3` repeats the input (3 × 3 = 9), the hook `(times square) 3`
squares the right copy (3 × 9 = 27), and the fork `(double times square) 3`
also doubles the left copy (6 × 9 = 54). With two inputs, reflex swaps
them, a hook transforms only the right input, and a fork sends both
inputs to each outer verb.

Descriptions preserve the verb tree and distinguish `times` from `*`. `apply` and `map` can raise domain or
result-rank errors. An empty sum returns zero. An empty mean returns NaN.

## Vocabulary and valences

Read one-input `plus` and `minus` as starting from zero, and `times` and
`divide` as starting from one. On 5 they give 5, −5, 5 and 0.2 respectively.
These defaults explain the results without rewriting the expression.
Unary `plus` preserves Boolean data, `minus` negates positive floating zero
to negative zero, and `times` promotes types as multiplication by integer one does.

Read each column separately. The J symbol accepts the operations in its row.
For example, `* _5` means `sign _5`, while `3 * _5` means `3 times _5`.
Use `times _5` to multiply by one. A word confined to one column requires
that argument count even inside a train. For example, `square insert`
would need a two-input `square`. Use `nand insert` for Boolean NAND reduction.

| Symbol | One argument | Two arguments |
| --- | --- | --- |
| <code data-mojj><strong>&#93;</strong></code> | <code data-mojj><strong>identity</strong></code>, <code data-mojj><strong>right</strong></code> | <code data-mojj><strong>identity</strong></code>, <code data-mojj><strong>right</strong></code> select the right argument |
| <code data-mojj><strong>&#91;</strong></code> | <code data-mojj><strong>left</strong></code> returns its input | <code data-mojj><strong>left</strong></code> selects the left argument |
| <code data-mojj><strong>+</strong></code> | <code data-mojj><strong>plus</strong></code> | <code data-mojj><strong>plus</strong></code> |
| <code data-mojj><strong>-</strong></code> | <code data-mojj><strong>minus</strong></code>, <code data-mojj><strong>negate</strong></code> | <code data-mojj><strong>minus</strong></code> |
| <code data-mojj><strong>&#42;</strong></code> | <code data-mojj><strong>sign</strong></code> | <code data-mojj><strong>times</strong></code> |
| <code data-mojj><em>1</em><ins>&amp;</ins><strong>&#42;</strong></code> | <code data-mojj><strong>times</strong></code> multiplies by one | — |
| <code data-mojj><strong>%</strong></code> | <code data-mojj><strong>divide</strong></code> gives the reciprocal | <code data-mojj><strong>divide</strong></code> uses Float64 (0 ÷ 0 yields NaN) |
| <code data-mojj><strong>&#42;:</strong></code> | <code data-mojj><strong>square</strong></code> | <code data-mojj><strong>nand</strong></code> |
| <code data-mojj><strong>+:</strong></code> | <code data-mojj><strong>double</strong></code> | <code data-mojj><strong>nor</strong></code> |
| <code data-mojj><strong>%:</strong></code> | <code data-mojj><strong>sqrt</strong></code>, <code data-mojj><strong>root</strong></code> take the square root | <code data-mojj><strong>root</strong></code> takes the principal real nth root |
| <code data-mojj><strong>#</strong></code> | <code data-mojj><strong>tally</strong></code> counts leading items | <code data-mojj><strong>copy</strong></code>, <code data-mojj><strong>filter</strong></code> replicate or select items |
| <code data-mojj><strong>&#91;:</strong></code> | <code data-mojj><strong>cap</strong></code> only as the left branch of a fork | Same restriction |
| <code data-mojj><strong>+</strong><ins>/</ins></code> | <code data-mojj><strong>sum</strong></code> inserts plus | <code data-mojj><strong>sum</strong></code> makes an addition table |
| <code data-mojj>(<strong>+</strong><ins>/</ins> <strong>%</strong> <strong>#</strong>)</code> | <code data-mojj><strong>mean</strong></code> computes the average | <code data-mojj><strong>mean</strong></code> uses a fork over table, divide and copy |

| Symbol | One argument | Two arguments |
| --- | --- | --- |
| <code data-mojj><strong>&lt;.</strong></code> | <code data-mojj><strong>floor</strong></code> | <code data-mojj><strong>min</strong></code>, <code data-mojj><strong>minimum</strong></code> |
| <code data-mojj><strong>&gt;.</strong></code> | <code data-mojj><strong>ceiling</strong></code>, <code data-mojj><strong>ceil</strong></code> | <code data-mojj><strong>max</strong></code>, <code data-mojj><strong>maximum</strong></code> |
| <code data-mojj><strong>&#124;</strong></code> | <code data-mojj><strong>abs</strong></code> gives the magnitude | <code data-mojj><strong>residue</strong></code> |
| <code data-mojj><strong>^</strong></code> | <code data-mojj><strong>power</strong></code>, <code data-mojj><strong>pow</strong></code> use base e | <code data-mojj><strong>power</strong></code>, <code data-mojj><strong>pow</strong></code> |
| <code data-mojj><strong>^.</strong></code> | <code data-mojj><strong>log</strong></code>, <code data-mojj><strong>logarithm</strong></code> use base e | <code data-mojj><strong>log</strong></code>, <code data-mojj><strong>logarithm</strong></code> use the left base |
| <code data-mojj><strong>o.</strong></code> | <code data-mojj><strong>circle</strong></code> multiplies by π | <code data-mojj><strong>circle</strong></code> selects a real circular or hyperbolic function |
| <code data-mojj><strong>=</strong></code>, <code data-mojj><strong>&#126;:</strong></code>, <code data-mojj><strong>&lt;</strong></code>, <code data-mojj><strong>&gt;</strong></code> | Unsupported | <code data-mojj><strong>equal</strong></code> (<code data-mojj><strong>eq</strong></code>), <code data-mojj><strong>unequal</strong></code> (<code data-mojj><strong>ne</strong></code>), <code data-mojj><strong>less</strong></code> (<code data-mojj><strong>lt</strong></code>), <code data-mojj><strong>greater</strong></code> (<code data-mojj><strong>gt</strong></code>) compare elements |
| <code data-mojj><strong>&lt;:</strong></code> | <code data-mojj><strong>decrement</strong></code> | <code data-mojj><strong>less&#95;equal</strong></code>, <code data-mojj><strong>le</strong></code> |
| <code data-mojj><strong>&gt;:</strong></code> | <code data-mojj><strong>increment</strong></code> | <code data-mojj><strong>greater&#95;equal</strong></code>, <code data-mojj><strong>ge</strong></code> |
| <code data-mojj><strong>-:</strong></code> | <code data-mojj><strong>halve</strong></code> | <code data-mojj><strong>match</strong></code> compares whole arrays |
| <code data-mojj><strong>-.</strong></code> | <code data-mojj><strong>complement</strong></code>, <code data-mojj><strong>not</strong></code> subtract from one | Unsupported |
| <code data-mojj><strong>+.</strong></code>, <code data-mojj><strong>&#42;.</strong></code> | Unsupported | <code data-mojj><strong>or</strong></code>, <code data-mojj><strong>and</strong></code> |

`sin` and `cos` expand to `1&o.` and `2&o.`. The selectors 1 through 3 compute sine, cosine, and tangent. Selectors 5 through 7 compute their hyperbolic counterparts. Negative selectors compute inverse functions over their real domains. Expressions that require a complex noun raise a domain error.

## Array vocabulary

| Symbol | One argument | Two arguments |
| --- | --- | --- |
| <code data-mojj><strong>&#36;</strong></code> | <code data-mojj><strong>shape</strong></code> | <code data-mojj><strong>reshape</strong></code> |
| <code data-mojj><strong>i.</strong></code> | <code data-mojj><strong>iota</strong></code> generates integer indices | Unsupported |
| <code data-mojj><strong>,</strong></code> | <code data-mojj><strong>ravel</strong></code> | <code data-mojj><strong>append</strong></code> |
| <code data-mojj><strong>,.</strong></code> | <code data-mojj><strong>stitch</strong></code> makes a table | <code data-mojj><strong>stitch</strong></code> |
| <code data-mojj><strong>,:</strong></code> | <code data-mojj><strong>laminate</strong></code> adds a leading axis | <code data-mojj><strong>laminate</strong></code> |
| <code data-mojj><strong>{</strong></code> | Unsupported | <code data-mojj><strong>gather</strong></code> selects leading items by integer index |
| <code data-mojj><strong>{.</strong></code> | <code data-mojj><strong>head</strong></code> | <code data-mojj><strong>take</strong></code> fills beyond bounds |
| <code data-mojj><strong>{:</strong></code> | <code data-mojj><strong>tail</strong></code> | Unsupported |
| <code data-mojj><strong>}.</strong></code> | <code data-mojj><strong>behead</strong></code> drops the first item | <code data-mojj><strong>drop</strong></code> |
| <code data-mojj><strong>}:</strong></code> | <code data-mojj><strong>curtail</strong></code> drops the last item | Unsupported |
| <code data-mojj><strong>&#124;.</strong></code> | <code data-mojj><strong>reverse</strong></code> | <code data-mojj><strong>rotate</strong></code> |
| <code data-mojj><strong>&#124;:</strong></code> | <code data-mojj><strong>transpose</strong></code> reverses axes | <code data-mojj><strong>transpose</strong></code> reorders axes |

`i. 2 3` produces a two-row, three-column matrix. `+/ i. 2 3` sums the rows to produce `3 5 7`. Use `+/"1 i. 2 3` to sum each row separately and obtain `3 12`. `1 2 3 +/ . * 4 5 6` computes the dot product 32. The same expression accepts conforming matrices.

## Parsing and modifiers

The parser implements the retained rows of the
[J parse table](https://www.jsoftware.com/help/dictionary/dicte.htm), including
noun sentences, hooks, forks, longer verb trains, parentheses, adverbs, and
conjunctions. It has no conventional arithmetic precedence: `10 % 3 + 2` is 2.
A train used in a sentence needs grouping: `(- *:) 3` is -6, while `- *: 3` is -9.

A **noun** denotes data. A **verb** takes one noun argument in a **monadic
application** or two in a **dyadic application**. Both applications produce a noun.

**Modifier** is the collective term for **adverbs** and **conjunctions**. An
adverb takes one operand on its left. For example, `+ insert` derives the sum
verb from `+`. A conjunction takes a left and a right operand. In
`numpy.sum axis 0`, the left operand is the verb `numpy.sum`, the conjunction
is `axis`, and the right operand is the noun `0`. The whole phrase is a
**derived verb**. In `numpy.sum axis 0 A`, that verb takes one argument, `A`.

You can define a postfix modifier with one verb parameter. Read
`modifier betweenNeighbors f is behead f curtail` as “between neighbors,
apply *f* to each next value and its predecessor.” In `minus betweenNeighbors`,
`f` stands for `minus`, so the phrase computes next minus previous.
Substitute `plus` to add the same pairs. [Run the neighbor measures poem](../examples/algorithms/neighbor-measures.mojj).

The parameter denotes the same verb wherever it occurs in the body.
This native Mojo expression uses it twice.

<pre data-mojj="mojo"><code>comptime NegateDifference = Expr["<ins>modifier</ins> <ins>twice</ins> <strong>f</strong> is <strong>f</strong> <ins>of</ins> <strong>f</strong>\n<strong>minus</strong> <ins>twice</ins>"]</code></pre>

Applied to 7 and 3, it computes their difference and then negates it,
giving −4. The outer application in `f of f` is monadic. Each declaration
occupies one line before its uses. In a script or prompt session its name
remains available to later sentences. A body can use its parameter, literals,
and built-in words. In `sum of halve of plus betweenNeighbors`, the modifier
applies to `plus`. Group a compound operand in parentheses to modify it as a unit.

A **train** forms a verb by juxtaposition. Two verbs form a **hook**,
as in `(- square)`. Three verbs form a **fork**, as in `sum divide tally`. The three tokens in `numpy.sum axis 0`
form a verb by conjunction.

| Word | Symbol | Grammatical role | Meaning |
| --- | --- | --- | --- |
| <code data-mojj><ins>of</ins></code> | <code data-mojj><ins>@:</ins></code> | Conjunction | Whole-result composition, with infinite ranks |
| <code data-mojj><ins>atop</ins></code> | <code data-mojj><ins>@</ins></code> | Conjunction | Composition at the right verb's ranks |
| <code data-mojj><ins>insert</ins></code> | <code data-mojj><ins>/</ins></code> | Adverb | Right-grouped reduction or dyadic table |
| <code data-mojj><ins>bind</ins></code> | <code data-mojj><ins>&amp;</ins></code> | Conjunction | Bind a noun, or apply the right verb to each argument of the left verb |
| <code data-mojj><ins>repeat</ins></code> | <code data-mojj><ins>^:</ins></code> | Conjunction | Apply a verb a fixed number of times |
| <code data-mojj><ins>reflex</ins></code> | <code data-mojj><ins>&#126;</ins></code> | Adverb | Apply a dyad to the same argument twice, or swap its arguments |
| <code data-mojj><ins>derivative</ins></code> | — | Adverb | Derive a composable monadic scalar verb |
| <code data-mojj><ins>rank</ins></code> | <code data-mojj><ins>"</ins></code> | Conjunction | Apply a verb to cells of specified ranks |
| <ins>axis</ins> | — | Conjunction | Select a dimension for a supported array verb |
| <ins>flood</ins> | — | Conjunction | Grow labeled regions using a priority verb and a child-label verb |
| <code data-mojj><ins>prefix</ins></code> | <code data-mojj><ins>&#92;</ins></code> | Adverb | Prefixes, sliding windows, or disjoint blocks |
| <code data-mojj><ins>suffix</ins></code> | <code data-mojj><ins>&#92;.</ins></code> | Adverb | Suffixes or complements of windows |
| <code data-mojj><strong>dot</strong></code> | <code data-mojj><strong>+</strong><ins>/</ins> <ins>.</ins> <strong>&#42;</strong></code> | Verb | Contract the last left and first right axes |
| `group … end` | `( … )` | Grouping punctuation | Group a phrase |

In the spelling `+/ . *`, the adverb `/` derives `+/` and the conjunction
`.` combines `+/` and `*`. The single word `dot` names the resulting verb.

`derivative` differentiates a scalar verb symbolically. For example,
`(square of sin) derivative` computes `2 sin(x) cos(x)`. The result is an
ordinary composable verb: `square derivative of sin` computes `2 sin(x)`,
while `square of sin derivative` computes `cos(x)` squared. A postfix
`derivative` binds its immediate verb; group a compound operand to
differentiate the whole composition. Repeating it differentiates the result.

The supported rules cover identity, scalar literal constants, increment,
decrement, negation, doubling, square, unary `times`, `sin`, `cos`, and `numpy.tanh`.
`times derivative` gives one. Neither `sign` nor unary `*` has a symbolic rule.
The corresponding
`numpy.positive`, `numpy.negative`, `numpy.square`, `numpy.sin`, and
`numpy.cos` words are supported too. Bound circle selectors 1, 2, and 7 have
the same rules. Composition uses the chain rule. Hooks, forks, and reflexes
using addition, subtraction, or multiplication use the sum and product rules.
Literal noun bindings support these three arithmetic dyads.

`describe()` shows the generated phrase under `scalar_derivative(...)`.
Derivative construction shares syntax nodes and keeps the parser's limits
of 64 nodes and 16 nesting levels. Evaluation uses ordinary verbs; syntax
sharing does not promise evaluation caching or an optimization. Unsupported
leaves report their source location. The derived verb accepts one scalar,
converts it to Float64, and returns a Float64 scalar; arrays and dyadic calls
raise errors. This is symbolic real differentiation evaluated in Float64,
with ordinary floating-point rounding, rather than a derivative of rounding
or an array gradient. The Python `prepare` entry point accepts scalar verb
phrases containing `derivative` with the same rules and a separate bounded
instruction budget.

Native Mojo callers can associate an opaque scalar wrapper with a supplied
slope using [`Rule` and `Chain`](AUTODIFF.md#supply-scalar-slopes-through-typed-composition).
That explicit typed API does not register rules with this modifier.

In `surface (priority flood childLabel) seeds`, both arguments are nonempty
matrices of the same shape. Each can contain integers or Booleans (0 and 1).
Heights in `surface` range from 0 to 255.
In `seeds`, positive integers label the starting pixels and zero marks
unclaimed pixels. Supply at least one seed. The result is a new label matrix.
The left verb maps each pixel's height to an integer priority from 0 to 255.
The right verb maps a parent's label to the positive integer label its newly
claimed neighbors receive. The lowest priority visits first. Ties follow
arrival order, starting with seeds in row-major order and visiting neighbors
up, left, right, then down. [Runnable watershed example](../examples/algorithms/watershed.mojj)

For a flood whose neighbor and labeling rules are themselves Mojj sentences, use the CLI’s [priority worklist block](CLI.md#visit-sites-in-priority-order). Its body can read and update several named arrays on each visit.

Use `u ^: n`, `u repeat n`, or the typed `jj.Repeat[Op, n]` for a literal integer
from 0 through 1024. Each step uses the noun produced by the previous step.
For example, `(+: ^: 3) 2` doubles three times and returns 16.
With two arguments, each step keeps the original left argument, so
`2 (+ ^: 3) 10` returns 16. At count zero either valence returns the right
argument without invoking the verb. The limit applies to each repetition
operator. Nested operators can do more work. At count one, the derived verb
retains the operand’s ranks. At zero and at counts above one it has infinite
rank in each argument. This matters when composing with rank-sensitive `@`.

Rank accepts one, two, or three literal integers. One sets all ranks. Two specify left and right ranks, and the monad uses the right rank. Three specify monad, left, and right in order. A negative rank counts back from the argument rank, and `_` selects the whole argument.

Modifiers bind according to J, including to a preceding derived verb.
`*:@(+/)` squares the sum; `*:@+/` inserts the dyad `*:@+`. On `1 2 3 4`
they produce 100 and 6770404. `-/ 1 2 3` is `1 - (2 - 3)` = 2.

`@` and `@:` differ in rank. With vectors `1 2 3 4` and `7 5 3 2`,
`*/ @: +` returns 2016; `*/ @ +` returns `8 7 6 6`.
Atomic dyads use prefix shape agreement. An atom extends over every axis. A length-one
vector is not an atom and does not broadcast to a longer vector.

Numeric literals include signed Int64 integers, decimal Float64 values, and
decimal exponents from −308 through 308. Decimal values round once to the
nearest Float64, with ties to even. Values that round to zero keep their sign.
Values that round to infinity raise a syntax error. J's underscore denotes a
negative sign in `_3.5` and `1e_2`. Whitespace-separated numbers form a vector.
Literal 0 and 1 use Boolean storage where appropriate. Counts and integer
arithmetic retain integer storage.
`2:` denotes a constant verb. A noun at the left of a fork also denotes a
constant branch. Noun binding supports scalar/vector nouns and noun sentences:
`10&-`, `-&10`, `0.5&*`, `(10 + 2)&-`.

Names are case-sensitive whole tokens. Space, tab, CR, and LF are whitespace;
a triple-quoted Mojo string can span several lines within one phrase. Punctuation delimits words. Words and symbols may be mixed. Unsupported
operators, names, assignments, Unicode, and arbitrary
modifier trains are rejected in standalone phrase literals. The [Mojj CLI](CLI.md) adds assignment and session names for nouns and verbs.

## NumPy array words

Scientific phrase words use the 121 exact qualified spellings in the
[qualified vocabulary](inventory/qualified-words.csv). For example:

```text
numpy.sum axis 0 A
entropyTerms is numpy.sum of scipy.special.entr
entropyTerms probabilities
```

Each spelling retains its operation's valences, axes, dtypes and shapes.
Descriptions preserve the qualified word and expression structure. Lookup is
exact: `numpy.sum.extra` and `scipy.special.log.expit` are unknown words, while
`scipy.special.log_expit` keeps the underscore within its final segment.
Whitespace around a period does not qualify a name. Flat phrase spellings are
unregistered and follow ordinary identifier semantics: `numpy_sum` can name
local data or an authored verb. Native Mojo functions such as `jj.numpy_sum`
keep their API symbols. Typed-only exports do not become phrase words.

`numpy` and `scipy` may still name ordinary local data, independently of these
qualified words. Their roots are reserved for scientific lookup rather than
file imports, and qualified definitions are reserved for the library. Lookup
does not import NumPy, SciPy, or any other host package. Existing `i.`, `o.`,
decimal literals, and the `+/ . *` inner product keep their J meanings.

The `numpy.` words implement selected NumPy array operations. Each word
has its own dtype and option limits.
The `axis` conjunction takes a supported array verb on its left and one integer
literal on its right. In `numpy.sum axis 0`, the noun `0` selects the first
dimension. In `sum rank 1`, the noun `1` specifies the rank of each cell
passed to `sum`. On a matrix, the first phrase sums down each column and
the second sums across each row. Axes count from zero,
and negative axes count back from the end (`_1` selects the last dimension).

| Phrase | Default | Supported shapes and options |
| --- | --- | --- |
| <code data-mojj><em>x</em> <strong>numpy.add</strong> <em>y</em></code> | Add elementwise | Align trailing dimensions, extending missing and length-one dimensions. Incompatible lengths raise an error. |
| <code data-mojj><em>x</em> <strong>numpy.subtract</strong> <em>y</em></code> | Subtract elementwise | Broadcast as for add and compute left minus right. |
| <code data-mojj><em>x</em> <strong>numpy.multiply</strong> <em>y</em></code> | Multiply elementwise | Broadcast as for add and multiply corresponding values. |
| <code data-mojj><em>x</em> <strong>numpy.divide</strong> <em>y</em></code> | Divide elementwise | Broadcast as for add and divide left by right. Nonzero finite values divided by signed zero yield signed infinity. Zero divided by zero yields NaN. |
| <code data-mojj><em>x</em> <strong>numpy.convolve</strong> <em>y</em></code> | Full-mode convolution of two nonempty Float64 vectors | Both operands must be one-dimensional Float64 vectors with at least one element. Same and valid stay typed. |
| <code data-mojj><em>x</em> <strong>numpy.correlate</strong> <em>y</em></code> | Valid-mode correlation of two nonempty Float64 vectors | Both operands must be one-dimensional Float64 vectors with at least one element. Full, same, and other modes stay typed. |
| <code data-mojj><em>sorted</em> <strong>numpy.searchsorted</strong> <em>keys</em></code> | Insertion indices with side LEFT | Left is a sorted vector and right is the keys. Returns Int64 indices with the shape of the keys. `NumpySearchSide.RIGHT` stays typed. A search array that is not one-dimensional is an error. |
| <code data-mojj><em>data</em> <strong>numpy.take</strong> <em>indices</em></code> | Gather in flattened row-major order with mode RAISE | Left is the data and right is the Int64 indices. The phrase flattens the data and uses RAISE. A selected axis and the other modes stay typed. The J verb `take` is unchanged. |
| <code data-mojj><em>data</em> <strong>numpy.take&#95;along&#95;axis</strong> <em>indices</em></code> | Gather along the last axis with Int64 indices | Left is the data and right is the Int64 indices. `numpy.take_along_axis axis k` gathers along axis `k`. Other axes may broadcast. Flattening with `axis=None` stays typed. |
| <code data-mojj><strong>numpy.fliplr</strong> <em>y</em></code> | Reverse the second axis | The result is an owned copy. A vector or a scalar raises an error. |
| <code data-mojj><strong>numpy.flipud</strong> <em>y</em></code> | Reverse the first axis | The result is an owned copy. A scalar raises an error. |
| <code data-mojj><strong>numpy.transpose</strong> <em>y</em></code> | Reverse the axis order | The result is an owned copy with reversed dimensions. A vector or a scalar keeps its shape. An axes list stays typed. The J verb `transpose` is unchanged. |
| <code data-mojj><strong>numpy.gradient</strong> <em>y</em></code> | First derivative of a Float64 vector with spacing 1 and edge order 1 | Coordinates and edge order 2 stay typed. Fewer than two samples is an error. |
| <code data-mojj><strong>numpy.diff</strong> <em>y</em></code> | First differences along the last axis | `numpy.diff axis k` subtracts adjacent values along axis `k`. An axis of length zero or one gives an empty axis. A scalar raises an error. |
| <code data-mojj><strong>numpy.sum</strong> <em>y</em></code> | Sum all atoms into a scalar | `numpy.sum axis k` removes that dimension. Float64 stays Float64. Bool and Int64 yield Int64. Empty lanes give zero. A scalar accepts axis `0` or `_1`. |
| <code data-mojj><strong>numpy.cumsum</strong> <em>y</em></code> | Cumulative sums of the flattened values | With `axis k`, preserve the dimensions and accumulate each lane in input order. A scalar becomes a one-element vector. |
| <code data-mojj><strong>numpy.cumprod</strong> <em>y</em></code> | Cumulative products of the flattened values | The axis, shape and scalar rules are the same as for `numpy.cumsum`. |
| <code data-mojj><strong>numpy.sort</strong> <em>y</em></code> | Stable ascending sort along the last axis | `numpy.sort axis k` sorts each lane along axis `k`. The result is an owned copy. |
| <code data-mojj><strong>numpy.argsort</strong> <em>y</em></code> | Stable index sort along the last axis | `numpy.argsort axis k` returns Int64 indices along axis `k`. NaNs sort last with stable ties. |
| <code data-mojj><strong>numpy.average</strong> <em>y</em></code> | Unweighted mean of all elements | With no `axis`, average every element. `numpy.average axis k` averages along axis `k`. An empty output is an error. |
| <code data-mojj><strong>numpy.trapezoid</strong> <em>y</em></code> | Unit-spacing trapezoidal rule | With no `axis`, integrate the last axis at spacing 1. `numpy.trapezoid axis k` removes that axis. Zero or one sample along the axis yields positive zero. A scalar raises. |
| <code data-mojj><strong>scipy.integrate.trapezoid</strong> <em>y</em></code> | Same unit-spacing trapezoid | Same evaluation and `axis` conjunction as `numpy.trapezoid`. |
| <code data-mojj><strong>scipy.integrate.cumulative&#95;trapezoid</strong> <em>y</em></code> | Cumulative trapezoidal rule | With no `axis`, integrate the last axis at spacing 1 and shorten that axis by one. `scipy.integrate.cumulative_trapezoid axis k` selects that lane. One sample becomes an empty axis. An empty axis is an error. A scalar raises. Coordinates and an initial value stay typed. |
| <code data-mojj><strong>scipy.integrate.simpson</strong> <em>y</em></code> | Composite Simpson rule | With no `axis`, integrate the last axis at spacing 1. `scipy.integrate.simpson axis k` removes that axis. An empty integration axis is an error. A scalar raises. Spacing other than 1 stays typed. |
| <code data-mojj><strong>scipy.special.logsumexp</strong> <em>y</em></code> | Log-sum-exp over all elements | With no `axis`, reduce every element. `scipy.special.logsumexp axis k` removes that axis. An empty lane is negative infinity. |
| <code data-mojj><strong>scipy.special.softmax</strong> <em>y</em></code> | Softmax probabilities | With no `axis`, normalize every element. `scipy.special.softmax axis k` normalizes that axis. The result keeps its shape. An empty reduction axis is an error. |
| <code data-mojj><strong>scipy.special.log&#95;softmax</strong> <em>y</em></code> | Log-softmax values | With no `axis`, normalize every element in log space. `scipy.special.log_softmax axis k` normalizes that axis. The result keeps its shape. An empty reduction axis is an error. |

For the table, `k` stands for a literal such as `0` or `_1`. In a session:

<pre data-mojj="mojj"><code><em>A</em> =: <em>2</em> <em>3</em> <strong>reshape</strong> <em>1.0</em> <em>2.0</em> <em>4.0</em> <em>3.0</em> <em>5.0</em> <em>8.0</em>
<em>offset</em> =: <em>10.0</em> <em>20.0</em> <em>30.0</em>
<strong>numpy.sum</strong> <ins>axis</ins> <em>1</em> <strong>numpy.diff</strong> <ins>axis</ins> <em>1</em> <em>A</em> <strong>numpy.add</strong> <em>offset</em></code></pre>

Adding the offset gives rows `[11, 22, 34]` and `[13, 25, 38]`. Their adjacent
differences are `[11, 12]` and `[12, 13]`, so the sentence returns `[23, 25]`.
The same words work in packaged `mojj.Expr` phrases. Typed Mojo callers can use
`mojj.numpy_add(x, y)`, `mojj.numpy_subtract(x, y)`, `mojj.numpy_multiply(x, y)`,
`mojj.numpy_divide(x, y)`, `mojj.numpy_diff(y, axis=-1)`, and `mojj.numpy_sum(y)`
or `mojj.numpy_sum(y, axis=k)`.

With two Int64 nouns, `numpy.add`, `numpy.subtract`, and `numpy.multiply`
return Int64 and wrap modulo 2⁶⁴ on overflow. The same rule applies to each
step of an Int64 `numpy.diff`, `numpy.cumsum`, `numpy.cumprod`, `numpy.sum`,
or `numpy.prod`. On Bool nouns the sums and products, including scans,
accumulate Int64 zeros and ones. For example,
`numpy.sum axis 1 (2 3 reshape 1 0 1 0 0 1)` gives the Int64 vector `2 1`.
On both integral types, `numpy.nansum` and `numpy.nanprod` give the same
results as `numpy.sum` and `numpy.prod`.
All three dyads also accept Bool × Int64 in either order and return Int64.
False contributes zero and true contributes one. Subtraction respects
argument order, so `1 numpy.subtract 3` gives `_2`. Multiplying by true
keeps the integer, including either signed endpoint. Multiplying by false
returns integer zero. The same trailing-axis broadcasting applies, including
scalar and empty shapes. For example, `1 0 1 numpy.multiply 30 58 _3` returns
`30 0 _3`. Mixing Float64 with Bool or Int64 raises a dtype error.

For two Bool nouns, `numpy.add` means OR and `numpy.multiply` means AND.
Both return Bool. Boolean subtraction raises a dtype error. Use
`numpy.diff` on a mask to find changes between adjacent atoms. For example,
`numpy.diff 1 1 0 1` gives the Bool vector `0 1 1`. The literals
`0` and `1` are Boolean in Mojj expressions. Use `1.0` for a Float64
offset or construct `jj.Noun(Int(1))` for a typed integer offset.

The shape-preserving unary words are `numpy.absolute`, `numpy.acosh`, `numpy.angle`, `numpy.arccos`, `numpy.arcsin`, `numpy.arctan`, `numpy.asinh`, `numpy.atanh`, `numpy.sqrt`, `numpy.square`,
`numpy.exp`, `numpy.exp2`, `numpy.expm1`, `numpy.log`, `numpy.log1p`, `numpy.log10`, `numpy.log2`, `numpy.sin`, `numpy.sinc`, `numpy.sinh`, `numpy.spacing`,
`numpy.cos`, `numpy.cosh`, `numpy.deg2rad`, `numpy.tan`, `numpy.tanh`, `scipy.special.expit`, `scipy.special.log_expit`, `scipy.special.logit`,
`numpy.i0`, `scipy.special.i0`, `scipy.special.i0e`, `scipy.special.i1`, `scipy.special.i1e`, `scipy.special.cbrt`, `scipy.special.log1p`, `scipy.special.erf`, `scipy.special.erfc`, `scipy.special.exprel`, `scipy.special.ndtr`, `scipy.special.softplus`,
`scipy.special.entr`, `numpy.sign`, `numpy.ceil`, `numpy.conjugate`, `numpy.floor`, `numpy.imag`, `numpy.nan_to_num`, `numpy.trunc`, `numpy.negative`, `numpy.positive`, `numpy.rad2deg`, `numpy.real`, `numpy.reciprocal`, `numpy.rint`, and `numpy.cbrt`. The broadcasting dyadic words are
`scipy.special.rel_entr`, `scipy.special.xlogy`, `scipy.special.xlog1py`, `numpy.maximum`, `numpy.minimum`, `numpy.copysign`, `numpy.arctan2`, `numpy.hypot`, `numpy.logaddexp`, `numpy.nextafter`, `numpy.fmod`, `numpy.heaviside`, and `numpy.power`.
`numpy.floor`, `numpy.ceil` and `numpy.trunc` accept Bool and Int64 as well
as Float64. For integral inputs they return an independent copy with the
same shape, dtype and values, including integers beyond Float64 precision.
`numpy.negative`, `numpy.square`, `numpy.sign` and `numpy.absolute` preserve
Int64 shapes and dtype without a Float64 conversion. Arithmetic wraps modulo
2⁶⁴, so negating or taking the absolute value of −2⁶³ returns −2⁶³.
Of these four words only `numpy.absolute` accepts Bool, returning a copy.
NumPy squares Bool into Int8, a dtype Mojj does not represent.

For Int64 and Bool, `numpy.real` and `numpy.nan_to_num` copy the input
and `numpy.imag` returns zeros with the same shape and dtype.
`numpy.positive` and `numpy.conjugate` copy Int64 inputs. Both reject
Bool. NumPy rejects Boolean positive and uses Int8 for Boolean conjugation.
For example, `numpy.imag numpy.signbit y` produces an all-false Bool
noun with the shape of `y`.

`numpy.rint` requires Float64, rounds halfway values to the nearest even integer and preserves
signed zero, independent of the caller's floating-point rounding mode.
`numpy.power` returns one when the base is one or the exponent is zero, including
when the other operand is NaN.
For a pair of opposite signed zeros, `numpy.maximum` returns +0 and
`numpy.minimum` returns −0 in either operand order.
For example, `numpy.log1p numpy.absolute y` applies both operations to each
Float64 value. The same names are available as typed Mojo functions.

`numpy.logical_not` accepts Bool, Int64 and Float64 nouns and returns a Bool
noun with the same shape. It is true only for false Bool, integer zero, and
either floating zero. NaNs (including signaling NaNs) and infinities return
false. It also composes with `numpy.any`, `numpy.all` and
`numpy.count_nonzero`, for example `numpy.count_nonzero of numpy.logical_not`
or `numpy.any axis _1 of numpy.logical_not`.

The kernels read owned row-major nouns, including values produced by Mojj
transpose and reverse. Each array result owns fresh storage. For the example
above, add, diff, and sum allocate element buffers of 48, 32, and 16 bytes.
The next kernel borrows each intermediate, so crossing those two boundaries
copies zero element bytes. The CLI separately copies 72 bytes of input elements
when it reads the two named bindings. These counts follow the storage operations
and exclude shape metadata, allocator overhead, and input construction.

Contiguous Float64 sums use pairwise addition. A reduction across strided elements of
a row-major noun adds them in input order. `numpy.mean` divides this sum by
the size of the reduced axis and returns NaN for an empty lane. `numpy.prod`
multiplies each lane in order, with empty product one. Typed callers can use
`keepdims=True` with sum, mean and product to retain reduced axes at size one. Floating-point
grouping can change the low bits of a sum, particularly after cancellation.

`numpy.min` and `numpy.max` reduce all elements or one signed axis. An empty
reduced dimension raises an error. With equal zeros, minimum prefers −0.0 and
maximum prefers +0.0. With multiple NaNs, Mojj returns the first in the lane.
`numpy.nanmin` and `numpy.nanmax` skip NaNs and include both infinities.
An all-NaN lane returns the first NaN with the quiet bit set. Mixed signed-zero
ties follow the same rules as minimum and maximum.

`numpy.nansum` and `numpy.nanmean` use the same summation order as sum and mean,
replacing each NaN with positive zero. The mean divides by the count of non-NaN
values, including infinities. An empty or all-NaN lane sums to positive zero
and averages to quiet NaN. A lone negative zero sums and averages to positive zero.
`numpy.nanprod` multiplies the non-NaN values. An empty or all-NaN lane gives one.
`numpy.ptp` returns maximum minus minimum with NaN propagation. A lone finite
value, including signed zero, is positive zero. A lone infinity is quiet NaN.
With multiple NaNs, Mojj returns the first in the lane with the quiet bit set.
An empty reduced dimension raises an error.

`numpy.var` and `numpy.std` take the population variance and standard
deviation using two passes. A signed axis selects the reduction dimension.
Typed callers can pass an integer `ddof` and `keepdims=True`.

Axis and shape errors raise Mojo errors. Float64 arithmetic produces IEEE Float64
values, including infinities and NaNs. The kernels do not issue Python warnings.
The scan words `numpy.cumsum` and `numpy.cumprod` flatten the input in
row-major order unless a signed axis is supplied. A scalar gives a length-one
vector. Each partial result includes the current element in input order.
For instance, `numpy.cumprod 1 1 0 1` gives the Int64 vector `1 1 0 0`.
Choosing the accumulator dtype, masked writes, writable output buffers, and arbitrary borrowed
NumPy-style views remain open.

## Dense linear algebra

| Phrase | Inputs | Result |
| --- | --- | --- |
| <code data-mojj><strong>diagonal</strong> <em>A</em></code> | Rank-two matrix of any supported dtype | Vector of the main diagonal, with the same dtype and length equal to the shorter axis |
| <code data-mojj><em>A</em> <strong>matmul</strong> <em>B</em></code> | Float64 matrices of shapes `[m,k]` and `[k,n]` | Float64 matrix of shape `[m,n]`. A zero-length contraction produces zeros. |
| <code data-mojj><em>A</em> <strong>solve</strong> <em>b</em></code> | Finite Float64 square matrix and a Float64 right-hand side of shape `[n]` or `[n,r]` | Owned solution to `A x = b`, with the shape of `b` |

For example, after `A =: 2 2 reshape 0.0 2.0 1.0 1.0`, the sentence
`A solve 4.0 3.0` gives `1.0 2.0`. The typed functions are
`mojj.diagonal(A)`, `mojj.matmul(A, B)`, and `mojj.solve(A, b)`.
Each returns a fresh noun. The CLI reserves all three operation names.

Use `A dot B` (or `A +/ . * B`) for Mojj’s right-grouped reduction.
The compiler recognizes `diagonal A dot B` and computes only the requested
entries on eligible Float64 matrices. It evaluates the ordinary product when
needed to preserve errors or the bits of a NaN. Use `A matmul B` when
BLAS-style rounding is acceptable. Its reduction order and last bits can
vary by backend. `mojj.matmul_native(A, B)` explicitly selects the Mojo kernel.

Typed callers can load a trusted LP64 OpenBLAS library once and reuse it for
serial Float64 matrix products. See the [provider example and lifetime requirements](../tests/openblas/README.md).

Eligible matrix products and solves can use Apple Accelerate on macOS.
Each operation has its own size policy and a native fallback. The solve uses
partial pivoting. It rejects nonfinite inputs and reports a zero pivot on
singular systems. A right-hand side with zero columns returns an empty result
without factorization. Extreme input scales use native direct division.
A small residual alone cannot guarantee an accurate solution for an
ill-conditioned matrix. The two backend policies were measured separately on
the M4. [Dense numerical experiments](../tests/perf/dense/README.md)

## Consumers

<pre data-mojj="mojo"><code>from mojj import Expr, Noun

var hook = Expr["<strong>minus</strong> <strong>square</strong>"].monad(Noun(3))
var difference = Expr["<strong>minus</strong>"].dyad(Noun(10), Noun(3))
var sentence = Expr["<em>10</em> <strong>divide</strong> <em>3</em> <strong>plus</strong> <em>2</em>"].value()</code></pre>

`monad` applies a verb to one noun and `dyad` applies it to two; both return
a `Noun`. `value` evaluates a complete noun sentence. A wrong consumer is a compile-time error. `describe()` works
at compile time for either kind of phrase.

Float64 convenience methods `apply(value)`, `map(data)`, and `reduce(data)`
check that the result is respectively a scalar, vector, or scalar. `map`
applies the verb to the whole vector; it does not force an arbitrary verb to
be elementwise. Each result owns fresh storage, and inputs remain unchanged.
Domain, unsupported-valence, shape, and result-rank failures are runtime errors.
Negative real square roots fail explicitly until complex nouns are supported.

## Bounds and validation

Limits are 512 ASCII source bytes, 64 AST nodes, 16 nested groups, and 16 derived
AST levels. A phrase can include up to eight modifier declarations within the
source limit. Repeated references to an operand share its syntax node. Alias
expansions count toward the node limit. Runtime vector lengths
are independent of these parser bounds. Syntax errors include a zero-based byte
offset into the original literal. A merely declared, unused alias need not
instantiate a method and is not itself a validation guarantee.

Tests compare typed, word, and symbolic trees and values; exercise J's semantic
discriminators; and check malformed/truncated inputs and exact parser bounds.
The compiler-failure driver first compiles a valid control and uses a timeout
for every compiler invocation. See [compatibility](COMPATIBILITY.md) for the
reference-validation status and numerical limits.
