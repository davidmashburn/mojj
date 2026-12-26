# Building array operations from S and K

Run `pixi run test-primitive-basis-constructive`. The same two reduction
rules compute NAND, shape, tally, ravel, axis-reversing transpose and
checked Int64 increment. The [definitions](arrays.sk) include all
arithmetic, decisions, recursion, list operations and index generation.
This is a reference calculus for encoded Mojj nouns. The Mojj parser
doesn't accept these programs.

## What the two rules buy

Application associates left. With unrestricted term size and reduction,
the only built-in reductions are

```text
K x y   → x
S f g x → (f x) (g x)
```

To translate a lambda binding x, replace x itself by S K K, a term
independent of x by K applied to that term, and an application by S
applied to the translations of its two children. Applying each translation
to an argument substitutes that argument for x, by induction on the term.
Eliminating innermost bindings first therefore represents every closed
untyped lambda term. This gives the idealized model its universality.
In particular, `fix f` expands to `f (fix f)` by self-application.
Lazy evaluation lets a fold on an empty list ignore the recursive call.

The [compiler and reducer](sk.py) link each definition only to earlier
ones, starting with S and K. A misspelled or recursively referenced name
fails at link time. Graph sharing avoids repeating reductions. The test
runner limits each observation to one million evaluator steps. Neither
the finite run nor the translation establishes universality of today's
Mojj phrase language.

## Where the information comes from

The [harness](check.py) encodes a noun as a function that supplies its
dtype, dimensions and row-major atoms to a consumer. Dtype tags 0, 1 and
2 denote Int, Float64 and Bool. Tags and extents are unary lists of true
bits. Each atom is a list of 64 bits (one for Bool), low bit first. A bit
selects one of two arguments. A list selects the empty case or passes its
head and tail to a handler. These constructors are themselves SK terms.

The host serializes inputs and observes outputs using inert markers.
Every input must round-trip. No expected field, index vector, arithmetic
callback or native operation enters the evaluated program. Even the
64-bit integers returned by shape and tally are constructed in the
calculus. Tally uses one for scalars and the first extent otherwise.

## Transpose by extending prefixes

Start with offset zero. For each source extent d, enumerate digits j
from zero through d − 1. For each j, traverse the previous offsets p
and emit p × d + j. For shape (2, 3) the successive lists are

```text
[0]
[0, 1]
[0, 3, 1, 4, 2, 5]
```

The multiplication and addition append a digit to a row-major source
index. Putting the new digit in the outer loop makes the newest axis
the slowest varying one. Inductively the visited axes are in reverse
order after every step. A scalar keeps the single offset zero. A zero
extent empties the list and all later steps preserve emptiness. The
output shape is reversed independently, retaining empty dimensions.

## Checks and limits

The [Mojo oracle](oracle.mojo) supplies 43 shapes per dtype. Those are
every shape of ranks zero through three with extents zero through two,
plus (2, 3), (2, 1, 3, 2) and (1, 2, 0, 3, 1). Each of 129 nouns gets
four native comparisons by dtype, shape and exact atom bits, including
negative zero and distinct NaN payloads. NAND gets all four input pairs.

The increment program propagates a carry through low ones. It rejects
the whole noun if any atom has 63 low ones and a zero sign bit. Its
result is an empty list on error or a singleton list containing the
output noun. The native increment oracle is the monadic arm of
`GreaterEqual`. The 67 cases cover 2ᵏ − 1 for k from 0 through 63,
a signed matrix, a vector containing Int.MAX and an empty matrix.
Two cases must reject. Error text is outside the comparison.

This is a sufficient basis for these encoded computations. It leaves
minimum cardinality, the cost of a practical native array basis, other
public operations, parser limits, differentiation and descriptions open.
Unary extents and list indexing make large shapes expensive. No timing
or resource equivalence is claimed. The [inline substitution study](../../../../docs/PRIMITIVE-BASIS.md#how-much-can-fixed-inline-substitution-remove)
asks a separate question about replacing a verb inside existing phrases.
