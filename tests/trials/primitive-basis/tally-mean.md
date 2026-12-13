# Leading count and the two mean valences

[tally.mojj](tally.mojj) compares two leading-count phrases with monadic
`tally`. [mean-tally.mojj](mean-tally.mojj) uses the second phrase as the
denominator of monadic `mean`. [tally-mean.mojo](tally-mean.mojo) checks
rank, shape, dtype, exact result bits, and errors through `Expr`.

## Monadic tally

`head of (append bind 1) of shape` bills monadic `head`, dyadic `append`,
monadic `shape`, and the Bool literal `1`. It takes the first extent
when shape is nonempty, and the appended `1` for a scalar. The extent
vector is Int, so appending the Bool preserves Int. The append route
constructs a length-`rank + 1` vector and checks its storage size.

The second route needs no extension.

```text
hasScalarRank is (less bind 1) of head of shape of shape
leadingCount is (head of shape) plus hasScalarRank
```

On a canonical dense noun of rank `r`, `shape` returns an Int vector
of length `r`. `head` on that vector returns its first axis length or
the Int fill `0` when the vector is empty. `shape of shape` returns the
one-atom vector `[r]`, so its head is less than `1` exactly for a scalar.
Adding the Bool indicator yields scalar Int `1` for scalars and the
first extent otherwise. The only addition to a nonzero extent is zero,
so even a leading extent of `Int.MAX` on an empty array is safe. The
phrase works at every representable rank. `shape` copies `O(r)` axis
metadata, and the other intermediate results have at most one atom.
Allocation failure is outside the dense-noun equivalence. The tracked
replay reaches rank 128, and independent probes reached rank 4,096
with empty inputs whose leading extent was zero or `Int.MAX`.

The five leaves are `HEAD/M`, `SHAPE_RESHAPE/M`, `LESS/D`,
`PLUS/D`, and the Bool scalar literal `1`. Wiring and reuse are free.
The phrase and `tally` both have whole-noun monadic rank and no
Float64 monad kernel. The tally arm can therefore be substituted at
monadic call sites such as rank, atop, and prefix. The certificate
covers the monadic evaluation of an already admitted expression.

## Monadic mean

`sum divide leadingCount` keeps the `+/ % #` fork's right fold and
division, and replaces only its denominator. It has seven leaves,
adding `modifier/INSERT/M` and `DIVIDE/D` to the tally recipe. The
fold also uses `PLUS/D`, which is already counted. Native and derived
mean have whole-noun monadic rank. On canonical dense nouns, the
generic evaluation preserves the original fold and division, including
the trailing cell shape, promotion, signed zero, arithmetic that
selects NaN payload bits, and errors from checked Int addition and
unrepresentable cell shapes.

The source AST selects some optimized paths. The tracked replay checks
729 triples of exceptional Float64 atoms in seven contexts with
floating-point contraction disabled. These cover `abs`, `divide`, and
`square` as direct maps and after subtraction, plus the adjacent
pair-mean sum. The independent review also ran the replay with the
default floating-point mode and checked scalar broadcasting before
maps, negative prefix windows, suffixes, and a window inner product
whose fast path recognizes native `tally`. Those results establish
bitwise agreement on the tested inputs.

## Source expressions

Keep the original public AST for parser admission and descriptions
when using these recipes for evaluation. For a source-level boundary
witness, surround the native verb or parenthesized recipe with `n`
copies of `minus of (` and the corresponding closing parentheses.
At `n = 12` for `tally` and `n = 11` for `mean`, the parser admits the
native expression and rejects the expanded source with its 16-level
nesting limit. The recipes also have their own structural descriptions.

## Dyadic mean

The dyad is `(+/ % #)` applied to two arguments. Its numerator is the
addition table, and its denominator is dyadic copy. The existing
[count-vector gather](copy-gather.mojj) succeeds on some inputs that
the native fork rejects. For
`x = 2 0` and `y = 10 20 30`, native mean raises
`copy count and item lengths disagree`. The substitution copies
`10 10` and returns a 2-by-3 Float64 array. For `x = _1 3` and
`y = 10 20`, native mean raises `copy counts must be nonnegative`.
The substitution copies `20 20` and returns a 2-by-2 array.

The same fork remains a full expansion if dyadic copy is available.
Its leaves are `modifier/INSERT/D`, `PLUS/D`, `DIVIDE/D`, and
`TALLY/D`. The proposal without `TALLY/D` still needs a replacement.
For diagnostic equivalence, the two messages above originate only
from the copy implementation. The numeric phrase vocabulary offers
no way to raise those messages independently of copy. The
[counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md) do not
require those messages, so this observation alone leaves
success/error equivalence open.
