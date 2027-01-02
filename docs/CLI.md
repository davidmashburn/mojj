# The Mojj command line

From the repository root, run `pixi run mojj`. Type a Mojj sentence and press Enter. A sentence that produces a value prints it. An assignment saves a noun or verb for later commands in the same session.

<pre data-mojj="text"><code>mojj&gt; <em>readings</em> =: <em>1</em> <em>2</em> <em>3</em> <em>4</em>
mojj&gt; <em>doubled</em> =: <em>2</em> <strong>*</strong> <em>readings</em>
mojj&gt; <strong>sum</strong> <em>doubled</em>
20
mojj&gt; <em>readings</em> =: <em>readings</em> <strong>+</strong> <em>10</em>
mojj&gt; <em>readings</em>
[11, 12, 13, 14]
mojj&gt; <em>doubled</em>
[2, 4, 6, 8]</code></pre>

A noun assignment evaluates the right side once. Reassigning `readings` does not recompute `doubled`; it retains the values calculated at its assignment. A failed assignment preserves the previous binding. Use `is` or `=:` to bind a name. Use `equal` or `=` to compare values.

You can also name a verb, including a fork, and apply it on a later line.

```console
mojj> avg =: sum divide tally
mojj> avg 1 2 3 4 5
3.0
```

A verb definition keeps the meanings of earlier verbs it uses. Reassigning one of those names later leaves the saved definition intact. The usual phrase limits apply after expanding named verbs.

For a definition such as `energy is sum of square`, the CLI can check the
phrase with the same cached native parser used by `explain`. It saves the
expanded source and skips compiling a REPL cell for the definition. A call
such as `energy readings` always uses the current noun. Changing
the grammar or pinned environment invalidates the parser cache. If the
parser cannot confirm a definition, the REPL handles the assignment as
usual. Replacing a noun also goes through the REPL to clear its value.

To reuse definitions from another file, put them in `stats.mojj`:

```text
helper is square
energy is sum of helper
samples is 3 4
```

Then write `import stats` and `stats.energy stats.samples` in the caller.
Each import resolves exactly `NAME.mojj` under one source root. The root defaults
to the script's directory for `mojj run FILE`, or the current directory for stdin
and the prompt. Set it explicitly with `mojj --source-root DIRECTORY run FILE`.
Nested imports use that same root.
Module names are single ASCII identifiers; `i` and `o` are reserved to preserve
the J spellings `i.` and `o.`. `numpy` and `scipy` are reserved scientific
roots. Their registered words `numpy.sum` and `scipy.special.entr` need no
import and are independent of ordinary data bindings named `numpy` or `scipy`.
Qualified definitions remain library-owned.

A module runs once per session in its own namespace and exposes its defined
nouns, verbs, modifiers, and frontier rules. Imports belong only to their
importing file and are not re-exported. Qualified members use exact names;
`stats.energgy` is an error. Helpers keep their defining file's meanings even
when the caller defines the same names. Nouns compute when their assignments
run; verbs retain phrase structure for later arguments. As in the prompt,
binding a session noun inside a derived verb requires a literal operand instead.

Import evaluates ordinary value sentences silently. Assignments and `visit`
mutations still run in source order. If any statement fails, loading stops there
and the caller receives no module binding. Earlier effects, including successful
dependency imports, remain; a later import retries the failed module. Circular
imports report their path. The ordinary file runner continues after errors as
described below.

To name a pattern that takes a verb, enter `modifier twice f is f of f`. Then
`increment twice 3` prints `5`. The same declaration works in a `.mojj` file.
See the [neighbor measures example](../examples/algorithms/neighbor-measures.mojj).

## Read the colors

Press Tab to complete a word. `numpy.s` offers `numpy.sum`, and
`scipy.special.` offers `scipy.special.entr`. An empty prefix offers core words
and local verbs and modifiers; scientific suggestions appear after a prefix.

The interactive prompt highlights each token as you type. Try `totals =: sum rank 1 readings` after assigning `readings`.

| Appearance | Role | In this sentence |
| --- | --- | --- |
| Bold cyan | Verb (an operation) | <code data-mojj><strong>sum</strong></code> adds the items |
| Green | Noun (data or a name for data) | <code data-mojj><em>readings</em></code> supplies the array, <code data-mojj><em>1</em></code> the rank, and <code data-mojj><em>totals</em></code> names the result |
| Underlined magenta | Modifier (adverb or conjunction) | <code data-mojj><ins>rank</ins></code> is a conjunction that applies <code data-mojj><strong>sum</strong></code> to rank-1 cells |

The same colors apply to symbols. In `+/ readings`, `+` is a verb and the adverb `/` modifies it to add across the items. Saved verbs take the verb color. New names take the noun color as you type. Pressing Enter evaluates the sentence and reports any undefined names.

Set `NO_COLOR=1` for plain input. Scripts, redirected output, and terminals with `TERM=dumb` also use plain text. The colors belong to the Mojj prompt started by `pixi run mojj`; the underlying Mojo REPL has its own display.

## Explain a phrase

To see which arguments belong to each verb, save the parser’s view as an HTML file and open it in a browser.

```sh
pixi run mojj explain --html 'numpy.sum axis 1 numpy.diff axis 1 A numpy.add offset' > phrase.html
```

In the preview, `numpy.sum` has the verb color, `axis` the conjunction color, and `1` the noun color. A thin underline joins them into one derived verb. Read the applications from the right. First, `A numpy.add offset` is a dyadic application. Then `numpy.diff axis 1` applies to its result, and `numpy.sum axis 1` applies to that result. Each monadic application has its own underline. Open **Inspect** to read the group names and their exact source text.

Try `(+ *:) 3` to see a hook inside a monadic application, or `X (+ * -) Y` to see a fork inside a dyadic application. Only the written phrase is analyzed. Names can stand for data you have yet to define.

Use `--stdin` to read a selection or multiline phrase. For an assignment, select the expression to the right of `=:`. Omit `--html` for JSON containing the original source, token roles, and groups in reduction order. Each range is a triple of role, start byte (inclusive), and end byte (exclusive).

In VS Code, select the phrase and run **Mojj: Explain Selection** to follow it as you type. An incomplete edit shows the parser’s diagnostic, and the underlines return when the phrase parses again. See the [extension setup](../editors/vscode/README.md).

Inside a running session, `:explain stats.energy` prints JSON for the expanded
phrase, including already imported helper definitions. It does not evaluate
the phrase or load more files. Its ranges refer to the expanded source in the
JSON; noun and modifier references retain their readable qualified names.
Standalone `mojj explain` does not process imports.

### Read a named verb

Start `bin/mojj --source-root examples/declarative` and enter

```console
import measures
:explain --definition measures.energy
```

```text
measures.energy is total of squared
  bound as (plus insert) of (times reflex)
```

The first line keeps the helper names from the definition. The second shows
what they meant when the verb was defined. Redefining a helper later leaves
both lines unchanged. Asking about the helper itself shows its current
definition. Inspection doesn't evaluate the verb or read the module again.

You can also open five built-in verbs one level at a time. Try
`:explain --definition mean` in a session, or run these commands directly.

```console
$ bin/mojj explain --definition mean
mean is sum divide #
$ bin/mojj explain --definition sum
sum is plus insert
```

For one input, `mean` divides the sum by the number of items. `sum`
inserts addition between the items. The same command shows `dot`, `sin`
and `cos`. Two symbols keep their original roles in these definitions.
Replacing `#` with `tally` would lose the two-argument form of `mean`.
The `*` in `dot` multiplies two inputs just like `times`, but their
[one-input meanings differ](WORDS.md). On its own, `* _5` gives −1
and `times _5` gives −5.

The parser compiles each displayed phrase once into a template, then
copies its tree when it sees the word. The syntax tests check argument
roles, literal types, source positions and error targets. A word like
`square` has no entry here. Its integer overflow message differs from
the one for `times reflex`.

### Read a named word's reference body

Use `--body` to follow a name down to the phrases used in reference
mode. The helpers come first, so each line uses words already introduced.

```console
$ bin/mojj explain --body '#'
Reference definitions for one argument
  head is (0 bind gather) of (1 bind take)
  tally is head of (append bind 1) of shape
  No input was evaluated.
$ bin/mojj explain --body 'numpy.ptp axis _1 samples'
Reference definitions for one argument
  negate is right numpy.copysign ((0 bind minus) of (1.0 bind numpy.copysign)) for Float64
  negate is 0 bind minus for other accepted inputs
  numpy.negative is negate for Float64
  numpy.negative is numpy.multiply bind _1 for other accepted inputs
  numpy.max is numpy.negative of numpy.min of numpy.negative
  numpy.ptp is numpy.max minus numpy.min
  Each reduction uses axis _1.
  No input was evaluated.
```

For a definition that depends on the input type, this view lists both
phrases. At evaluation time, `numpy.negative` uses the second phrase
only for Int64. It rejects Bool. In the example, `numpy.max` accepts
only Float64, so both negations use `negate`.

To see how `drop` uses `take`, try `bin/mojj explain --body 'counts drop items'`.
The lines from `widths` to `retained` name intermediate verbs so you can
follow how each count changes. Dropping two rows from a five-row array
keeps the last three, so `retained` gives −3. The same helpers appear in
the definitions of `behead` and `curtail`.

The prompt accepts `:explain --body` with a saved verb or a call.
It prints the expanded phrase first. For a call, this view follows
the outer word using the given number of arguments. For example,
`+: samples` shows `double` and `flags +: mask` shows `nor`.
For a bare glyph with two definitions, the one-argument reading wins.
Use the name `nor` to ask for its two-argument definition directly.
A definition can use both kinds of calls. For example, `numpy.isfinite`
takes one argument and combines two masks with `nor`.
When a definition uses Boolean gates, the final note explains where
numeric inputs become bits. Try `bin/mojj explain --body nor` to see
how the four gates use `less` and `1`.
Use `--` before a phrase starting with a minus sign. For example,
`bin/mojj explain --body -- '-:'` shows the definition of `halve`.
See [named reference bodies](PRIMITIVE-BASIS.md#named-reference-bodies)
for the domain and rank rules that stay with each name.

### Find a checked implementation

A recipe pairs a written phrase with a native word that can evaluate it on
specified inputs. Look it up in either direction.

```console
$ bin/mojj explain --recipe 'numpy.isinf nor numpy.isnan'
numpy.isfinite can evaluate
  numpy.isinf nor numpy.isnan
  One Bool, Int64 or Float64 argument.
  No input was evaluated.
$ bin/mojj explain --recipe 'numpy.sqrt of numpy.var axis _1'
numpy.std axis _1 can evaluate
  numpy.sqrt of numpy.var axis _1
  One Float64 argument. The phrase keeps its own errors on other inputs.
  No input was evaluated.
$ bin/mojj explain --recipe 'numpy.logical_not numpy.all axis 0 numpy.logical_not samples'
numpy.any axis 0 can evaluate
  numpy.logical_not of numpy.all axis 0 of numpy.logical_not
  One Bool, Int64 or Float64 argument.
  No input was evaluated.
$ bin/mojj explain --recipe 'numpy.ptp axis _1'
numpy.ptp axis _1 can evaluate
  numpy.max axis _1 minus numpy.min axis _1
  One Float64 argument. The phrase keeps its own errors on other inputs.
  No input was evaluated.
$ bin/mojj explain --recipe 'numpy.sum halve (behead plus curtail) samples'
numpy.trapezoid can evaluate
  numpy.sum of halve of (behead plus curtail)
  One finite Float64 vector. Add panel areas with a pairwise sum.
  No input was evaluated.

$ bin/mojj explain --recipe 'rows ((plus insert) of (plus bind 0) of (less insert)) keys'
numpy.searchsorted can evaluate
  (plus insert) of (plus bind 0) of (less insert)
  Ascending Int64 vector on the left, Int64 keys on the right. Count strictly smaller rows.
  No input was evaluated.

$ bin/mojj explain --recipe scipy.special.expit
scipy.special.expit can evaluate
  numpy.reciprocal of increment of numpy.exp of numpy.negative
  One Float64 argument. The phrase keeps its own errors on other inputs.
  No input was evaluated.
```

In a session, try `finite is numpy.isinf nor numpy.isnan` followed by
`:explain --recipe finite`. The session expands the saved definition first.
Inspection looks at the outer verb or its call with one or two arguments. A larger phrase
may contain a recipe even when the outer verb has none.

Use the plural `--recipes` to find those inner phrases. For example, only
the middle two stages of this chain form a checked implementation.

```console
$ bin/mojj explain --recipes 'double of numpy.sqrt of numpy.var axis _1 of square'
numpy.std axis _1 can evaluate
  numpy.sqrt of numpy.var axis _1
  One Float64 argument. The phrase keeps its own errors on other inputs.
  No input was evaluated.
```

The same option works with `:explain` in a session. It follows calls and
whole-result composition (`of`) after lowering, stops at each matched phrase,
and checks independent noun arguments separately. A bare verb permits both
argument counts. Each shared match appears once per argument count. Other
combinators such as `rank` can change which cells a verb receives, so the
search stops there. Native words alone do not count as written phrases.
A match shows a candidate. Runtime guards and other optimizations determine
how a particular input runs.

Use `--definition` for the language's built-in definitions. A [recipe](PRIMITIVE-BASIS.md#checked-implementations-of-point-free-phrases)
describes a substitution for a particular call. It leaves the phrase's
printed form, rank and meaning with the other argument count intact.

For example, `bin/mojj explain --recipes '(equal bind _) or (equal bind __)'`
shows the registered phrase `numpy.isposinf or numpy.isneginf`. Each arm
can use its name or its comparison. The fold plan also uses the registered
spelling when an expanded phrase matches.

Try `bin/mojj explain --recipe equal` to see how a pair of strict comparisons
can implement equality. The shorter `less nor greater` fails on NaNs. Only
the full phrase, which checks that both arguments are ordered, qualifies.

Try `bin/mojj explain --recipe '2 plus 3'` to see the two
[addition phrases](BASIS-AT-A-GLANCE.md#how-can-subtraction-give-us-addition).
The integer phrase can use native addition on Int64 and Bool inputs.
If the sum overflows, the written subtraction still reports the error.
The floating phrase requires a finite Float64 on the right and a finite
number on the left. That restriction matters for `0.0 plus _9223372036854775808`.
The sum is representable, but the written phrase negates the right integer
before the subtraction can promote it.

Try `bin/mojj explain --recipe iota` for the
[fold that counts in either direction](BASIS-AT-A-GLANCE.md#how-do-we-count-without-a-counting-primitive).
The shortcut needs an Int64 atom or vector. The written fold ravels
its input, while native `iota` treats each row of a matrix separately.
A zero width also keeps the written path because a trailing grid can
overflow before the fold reaches that width.

Try `bin/mojj explain --recipe transpose` for the
[address grid](BASIS-AT-A-GLANCE.md#how-do-we-transpose-any-number-of-axes)
built by folding axis widths. For a nonempty matrix the compiler can
move the atoms directly. For scalars and vectors, gathering can rebuild
storage that native transpose copies unchanged. For empty arrays, an
intermediate grid can be too wide even when the result has no atoms.
In both cases a written fold keeps its own behavior.

The sign test `(less bind 0.0) of (1.0 bind numpy.copysign)` can use
`numpy.signbit` for Float64. The name also accepts integers, but the
written phrase needs floats. Even inside `numpy.sum`, the phrase still
reports the `numpy.copysign` error for an integer array.

A native word can implement several phrases. Try
`bin/mojj explain --recipe numpy.isposinf` to see both the sign test and
`equal bind _`. Asking about the written comparison returns just its match.
Use `--body` to see the [reference definition](PRIMITIVE-BASIS.md#named-reference-bodies)
that `Expr[..., optimize=False]` executes.

For example, try `bin/mojj explain --body 'numpy.ptp axis _1'`. Both
reductions in the body receive the last axis. The name keeps its own
argument rules and rank. In particular, replacing `numpy.isfinite` with
its fork inside `atop` can change the result shape.

### Inspect a mapped sum or mean

```sh
bin/mojj explain --folds 'sqrt of mean of (times reflex)'
```

The compiler recognizes `times reflex` as squaring. For a Float64 vector,
it can square each element as it adds from right to left, divide by the
length, then apply `sqrt`. A NaN total triggers replay of the written
calculation so the original NaN bits reach the outer verb.

To inspect an imported definition, start `bin/mojj --source-root examples/declarative`
and enter

```console
import measures
:explain --folds measures.rootMeanSquare
```

The session prints the expanded definition before the possible implementation.
Both commands use the compiler’s selection rules without evaluating data.
They show the outermost match first. If the root has no match, they check
independently evaluated noun operands. For example, try

```sh
bin/mojj explain --folds 'sqrt mean square halve A'
```

The nested plan starts at `mean`. It halves each value, squares it and
computes the mean. The separate `sqrt` call stays outside that plan.
The inspector stops at the first match on each branch and doesn't search
inside verb combinators such as `rank`. Use plain `:explain` for source ranges.

A single plan can contain up to 64 stages including the reduction and
outer verbs. A modifier such as `modifier twice f is f of f` can double
the number of steps at each use. Beyond the limit Mojj keeps the written
composition. Smaller expressions inside it may still use their own plans.
The compiler also limits each Float64 pointwise vector pipeline to 64
expanded stages. That limit applies separately to each pipeline, even
when there is no reduction.

To compare the two addition orders, try

```sh
bin/mojj explain --folds 'sum square A'
bin/mojj explain --folds 'numpy.sum square A'
```

The first groups additions from the right. The second uses NumPy's
[pairwise grouping](COMPATIBILITY.md#squaring-before-a-numpy-reduction).
Try `bin/mojj explain --folds 'sqrt of numpy.mean of square of halve'`.
The plan halves each value, squares it, computes the pairwise mean and
then takes the square root. The final map before the reduction determines
whether the plan can handle NaNs safely. The inspector describes a possible
implementation and leaves the input unknown.

### Count finite values without a mask

```sh
bin/mojj explain --folds 'numpy.sum axis _1 of (numpy.isinf nor numpy.isnan)'
```

Read this as “count the finite values in each row” for a matrix. A value
is finite when it is neither infinite nor NaN. The compiler recognizes
that test as `numpy.isfinite` and can add one for each match as it reads
the row. The plan also tells you when the written mask may still be
needed, such as a strided column traversal.

Try replacing `numpy.sum` with `numpy.any` or `numpy.all`. The inspector
shows which answer lets the scan stop early and what an empty row gives.
Use `--body` on the classifier alone to inspect its definition. Use
`--folds` on the composition to see how the two steps can run together.
Neither command evaluates the input.

## Continue a sentence on the next line

An open parenthesis gives you a continuation prompt. Close the group and press Enter to evaluate the whole sentence. The same rule works with piped input.

<pre data-mojj="text"><code>mojj&gt; <em>batches</em> =: (<em>2</em> <em>2</em> <strong>reshape</strong>
... <em>doubled</em>)
mojj&gt; <em>batches</em>
shape [2, 2] [2, 4, 6, 8]
mojj&gt; <strong>sum</strong> <ins>rank</ins> <em>1</em> <em>batches</em>
[6, 14]</code></pre>

Higher-rank arrays display their shape followed by the elements in row-major order. Enter `:quit` to leave the session. For a script, put the same commands in a text file without the prompts and run `pixi run mojj < readings.mojj`. Errors go to standard error. A script continues after a failed sentence and exits with a nonzero status if any sentence failed.

## Describe a watershed with a footprint

Run `pixi run mojj run examples/algorithms/footprint-watershed.mojj`. The final expression, `surface watershed markers`, returns a new label matrix with the shape of the surface. Heights are integers from 0 through 255. Positive markers supply the starting labels. A zero is available to claim.

The example defines `footprint` as a cross in a 3×3 binary matrix. Each one selects a neighbor relative to the center. Change just that noun to `1 3 reshape 0 0 1` and each label can spread only to the right. Either dimension can be any positive odd size. Offsets that fall outside the image are skipped. A pixel no seed can reach stays zero.

You can try two lines of the poem independently. With its original inputs, `0 fresh markers` returns `[1, 5]`, the still-unmarked neighbors of the upper-left pixel in row-major order. Given `waiting is 2 1 0` and `levels is 9 1 1`, `waiting chosen levels` returns site 2. Sites 2 and 1 tie for the lowest height, and site 2 arrived first. Changing `lowest` to `highest` in the definition picks site 0.

The prompt and file runner compose these named frontier rules. A visit gives each fresh pixel its parent's label as it enters the queue. The traversal reads the footprint at the time of the call, so rebinding it changes the next flood. The compiler recognizes this composition and emits a sparse bucket traversal. This syntax is currently specific to frontier rules in the CLI. [Read the runnable poem](../examples/algorithms/footprint-watershed.mojj)

## Visit sites in priority order

`visit site from frontier by priorities` starts with the site IDs in `frontier`. Each visit binds `site` to the waiting ID with the lowest priority. IDs with equal priority leave in arrival order. The priority vector is evaluated once and holds an integer from 0 through 255 for each site, starting at site zero.

<pre data-mojj="mojj"><code><em>priorities</em> =: <em>9</em> <em>1</em> <em>1</em>
<em>frontier</em> =: <em>2</em> <em>1</em> <em>0</em>
<em>order</em> =: <strong>iota</strong> <em>0</em>
<em>visit</em> <em>site</em> <em>from</em> <em>frontier</em> <em>by</em> <em>priorities</em>
    <em>order</em> =: <em>order</em> <strong>append</strong> <em>site</em>
<em>order</em></code></pre>

This prints `[2, 1, 0]`. To schedule more work inside the block, write `enqueue` followed by a noun sentence producing one site ID or a vector of IDs. A waiting site keeps its place if enqueued again. Once popped, it can be scheduled again. The block ends when the queue empties.

Indent each body statement by four spaces. Assignments and enqueues run in written order and use the current bindings. Assignments remain visible after the block, including any that completed before an error. A blank line submits the block at the interactive prompt. In a file, the next unindented statement or end of file closes it. Run a file with `pixi run mojj run FILE`. [Watershed with a growing frontier](../examples/algorithms/worklist-watershed.mojj)

## How execution works

The `mojj` launcher starts one `pixi run mojo repl` process with Mojj on
its import path. The running Mojo process owns the noun values.

When you evaluate a phrase, the launcher keeps the compiled function for
the rest of that session. The key is the exact source after resolving
module names, expanding verbs and including the modifier definitions.
Whitespace differences can produce separate entries. Assignments and
worklist commands follow their own paths.

<pre data-mojj="mojj"><code><em>energy</em> <em>is</em> <strong>sum</strong> <ins>of</ins> <strong>square</strong>
<em>data</em> <em>is</em> <em>3</em> <em>4</em>
<em>energy</em> <em>data</em>
<em>data</em> <em>is</em> <em>5</em> <em>12</em>
<em>energy</em> <em>data</em></code></pre>

The second call uses the same function with the current `data`, so it
prints `169` after the first call printed `25`. Changing `energy` to a
different phrase changes the key. A syntax error creates no entry. A
compiled phrase that fails on one input can run again on a new input.
Starting a new session clears both the names and the compiled functions.

Here is the batch example directly in the **Mojo REPL**. Start it with `cd src && pixi run mojo repl` from the repository root. Submit the block with a blank line.

<pre data-mojj="mojo"><code>from mojj import jj
var doubled = jj([2, 4, 6, 8])
var batches = jj["<strong>reshape</strong>"](jj([2, 2]), doubled)
print(jj["<strong>sum</strong> <ins>rank</ins> <em>1</em>"](batches).as_ints())  # [6, 14]</code></pre>

Use the Mojj prompt for array calculations. Use the Mojo prompt for Mojo imports, types, functions, or mixing Mojj with other libraries. At the Mojj prompt, names inside a sentence refer to saved nouns or verbs. In ordinary Mojo code, supply runtime data through the parentheses after `jj["phrase"]`.

Mojo also accepts a triple-quoted string for a single Mojj phrase. Line breaks separate tokens just like spaces. The following complete sentence gives the same row totals.

<pre data-mojj="mojo"><code>print(jj["""<strong>sum</strong> <ins>rank</ins> <em>1</em> (
    <em>2</em> <em>2</em> <strong>reshape</strong>
    <em>2</em> <em>4</em> <em>6</em> <em>8</em>
)"""]().as_ints())  # [6, 14]</code></pre>

Session names start with an ASCII letter and can contain letters, digits, and underscores. Registered Mojj vocabulary words, including `sign`, are reserved. Scientific operations use the exact qualified vocabulary; flat spellings such as `numpy_sum` are ordinary local names. Assignment stores scalars, arrays, and verbs. Use literals for noun operands inside a verb definition, such as the rank in `sum rank 1`. To give a verb a reusable name in Mojo, use a compile-time `Expr` as shown in the [words walkthrough](WORDS.md#run-it-as-a-program). Each input phrase is subject to the library’s [syntax limits](SYNTAX.md#bounds-and-validation).

## Primitive-basis trial tasks

[Primitive-basis trials](../tests/trials/primitive-basis/README.md) check that Mojj phrases decompose public array words under a fixed leaf set. See [PRIMITIVE-BASIS.md](PRIMITIVE-BASIS.md). From the repository root:

```sh
pixi run test-primitive-basis-indexing
```

runs native Mojo gather and index sweeps (`transpose.mojo`, rank-3 and rank-4 transpose, flip trials, `shape.mojo`). These assert whole domains against host reference formulas.

```sh
pixi run test-primitive-basis-mojj
```

evaluates every `tests/trials/primitive-basis/*.mojj` file with `bin/mojj run` (one fresh session per file), then runs `boolean.py`. The plain task fails when a phrase cannot be evaluated; it does not compare printed values.

Set `DERIVED_CHECK=1` to compare every display in each `source is …` block.
Unpaired trials use committed reference outputs. Passing explicit files
skips `boolean.py`. For example

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj \
  tests/trials/primitive-basis/fliplr.mojj \
  tests/trials/primitive-basis/flipud.mojj
```

The aggregate `pixi run test` includes native indexing and
`test-primitive-basis-grouped`. The grouped task checks all the same trial
outputs, combines up to 24 one-line sentences per Mojo REPL cell and stops
on the first error in each file. The ordinary CLI still submits each
sentence separately.
