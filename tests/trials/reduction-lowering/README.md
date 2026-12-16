# Preserve native reduction order without transposing the source

This separate experiment gathers each reduction cell through coordinate address
arithmetic and retains a whole accumulator cell. It invokes the native dyad on
the entire left cell and accumulator before advancing to the next right-fold
step. It therefore preserves the error order and homogeneous intermediate dtype
that the original [scalar-lane definitions](../reduction-reference/README.md)
do not preserve for every verb. It allocates no transposed copy of the complete
input. This is an executable scheduling prototype, not a production change or a
performance claim. [Lowering](lowering.mojo) · [Tests](run.mojo)

## Definition and semantic dependencies

For valid dense numeric source shape `s` and selected nonnegative axis `a`,
remove that axis to obtain cell shape `d`. Call its extent `A` and cell atom
count `F`. At step `k`, tabulate the cell whose coordinate `q` reads source
coordinate formed by inserting `k` at position `a`. The implementation computes
the row-major address directly from the shape and these digits. Start with
cell `A-1`; for `k=A-2` down to zero, replace the accumulator with
`Op.dyad(cell(k), accumulator)`.

The native oracle moves the selected axis to the front and then calls insert.
That transpose preserves the order of all other axes. Thus its row `k` has the
same shape, dtype and atom bits as the coordinate-gathered cell. Induction over
the fold steps gives the same whole-cell arguments to `Op.dyad`, including any
shape or dtype change returned by the preceding call. There is no final forced
reshape. Error ordering within each dyad is delegated to that same native dyad;
the prototype does not invent a new traversal order inside an arbitrary verb.

Shared dependencies are shape/dtype inspection, checked shape size, scalar
flat pick, coordinate loops, integer address arithmetic, typed cell
construction/append/reshape, dtype-indexed identity lookup, and actual native
whole-cell `Op.dyad`. The original coordinate mapping is implemented rather than
host-supplied. Rank-zero input is copied. Rank-one Float64 input preserves
native insert's advertised `has_float64_dyad`/`float64_dyad` branch; other cases
retain its sequence of scalar or whole-cell dyad calls.

Checked cell size precedes the empty-axis identity lookup. For source
`(0,Int.MAX,2)`, the cell shape `(Int.MAX,2)` overflows its checked atom count;
that error wins even when `Right` also lacks an identity. The fixture allocates
no atoms. For `(0,0)`, the cell size is representable and the missing identity is
still requested, despite there being no output atoms. For `(2,0)`, both actual
empty cells participate in a native dyad, including Bool-to-Int promotion for
addition. The prototype does not replace repeated empty-cell calls with a
single type query.

## Error order and promotion are different constraints

For `Logarithm` on `[-1,2;2,0;4,0]`, native insert first combines the final two
rows. Its second column reports two infinite logarithms before the first column
can reach negative base -1 in the next step. The new lowering reports the same
diagnostic. The runner also stores these logical rows along a trailing axis,
checking that direct coordinate gathering preserves the result without a
physical transpose in the lowering.

A separate **synthetic** atomic dyad demonstrates why changing the loop nesting
alone is insufficient for an array core with homogeneous cells. `PromoteOnZero`
performs checked addition, except a zero left argument forces a Float64 result.
For source `[1,0;Int.MAX,0;0,1]`:

1. The final two rows produce scalar results `Int.MAX` and Float64 `1`.
2. Whole-row assembly promotes both to Float64; `Int.MAX` rounds to `2^63`.
3. The next whole-row addition succeeds, producing Float64 `[2^63,1]`.

Both unchanged original reference models instead finish the first scalar lane
before assembling a result row. They attempt checked Int `1+Int.MAX` and raise
overflow. The runner imports those actual definitions for this comparison.
Native insert and the new whole-cell lowering agree on successful Float64
output. This constructed verb is evidence about the reference language's
promotion contract; it is not presented as a built-in Mojj word or an expansion
of the original four-verb domain.

## Reproduce and interpret the checks

Run with the pinned Mojo 1.1.0 environment from the repository root. The extra
include path lets the promotion probe reuse the frozen baseline definitions.

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src -I tests/trials/reduction-reference tests/trials/reduction-lowering/run.mojo
```

The runner repeats 2,744 matched comparisons: every axis of all rank-one through
rank-three shapes with extents `0..3`, Bool/Int64/Float64 sources, and
Plus/Minus/Times/Right, plus eight special Float64 comparisons with signed zeros,
NaNs and infinities. It compares shape, dtype and atom bits, or exact errors.
Twenty additional boundaries cover numeric anchors, scalar/singleton negative
zero, checked overflow, empty identity/shape ordering and the two Logarithm
fixtures. The promotion probe compares native insert, the new lowering and both
actual baseline definitions.

On baseline revision `ca8e421` with pinned Mojo 1.1.0, all 2,744 comparisons,
all 20 boundaries and the promotion witness passed.

## Storage, work and limits

For stable atomic cell shape, gathering all `A` cells reads `N=A*F` source atoms
and performs O(rN) coordinate address work. There are `A-1` whole-cell dyads.
Constructing cell metadata also costs O(Ar), including when the frame is empty.
Besides the source, up to three logical `F`-atom values can coexist during a
dyad: the gathered left cell, prior accumulator, and new result. Source/output
shape and coordinate metadata require O(r) integers. Dyad-internal buffers,
scalar nouns, list capacity and allocator overhead are excluded from this
derived payload bound. A shape-changing dyad can exceed it, so no general
`3F` bound is claimed for arbitrary verbs. An empty frame still performs the
specified sequence of whole-cell calls; an empty reduced axis requests the
identity and allocates only the output frame.

This trades the scalar-lane model's O(r) coordinate scratch for an accumulator
frame and gathered cell. It avoids the oracle's complete transposed input,
but no runtime, allocation or optimization measurements were made. The
prototype relies on existing whole-cell dyad semantics rather than deriving
arbitrary cell verbs from scalar kernels. Finite comparisons do not establish
parser/description substitution, all modifiers, malformed-storage admission or
all custom verbs. Public axis syntax, signed controls and NumPy reduction
semantics are outside scope. Full project suites were skipped for this isolated
research experiment.
