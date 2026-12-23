# Segmented dyadic copy trial

The ordinary staged trial emits four output bands of at most three whole
leading cells. A band builds the one-based output positions
`offset plus increment iota width`, uses a left search of cumulative counts
to find source rows, and appends the gathered cells to the preceding result.
Gather and append preserve the source dtype and trailing shape. The stages
reuse their bindings and never collect the position vectors or require a
rectangle of padded bands. Scalar sources use one seed atom and a final
reshape. Zero counts and zero-volume shapes skip the position vectors while
retaining the native result shape.

The helper also renders a two-axis version. This reads a bounded consecutive
set of source counts and emits all its output bands before advancing to the
next source set. Vector controls use the corresponding range of global
indices. Scalar controls repeatedly select the single converted count.
Local searches rebase only the resulting indices and gather cells directly
from the original source. Local source sets with zero counts emit no cells.
The generated source consists of ordinary noun assignments and displays. It
uses no source-level loop or conditional. The typed replay uses loops to
repeat the same assignments and offset guards.

## Bounds and remaining gaps

- Sixteen bands of width `2^59` cover every nonnegative Int64 extent. The
  code never computes their capacity product. An individual width is at most
  the remaining demand, so updating an offset cannot exceed the relevant
  extent. Increment acts on the index vector before adding the offset. At
  `Int.MAX`, a zero-width band has no element on which to form `offset + 1`.
  An individual Int64 band of width `2^59` needs at most `2^62` bytes under
  fixed-size allocation or fresh-list growth in the pinned toolchain.
- Output banding alone still expands a scalar count into one Int64 count per
  source row. For a Bool vector of length `2^59 + 1` and scalar count 1,
  native copy keeps just one count and its fresh Bool result list can grow
  to `2^60` bytes. The expanded fresh Int64 count list would grow to
  `2^60` entries requiring `2^63` bytes. These are arithmetic bounds.
  The two-axis form confines expanded counts, cumulative ends, positions,
  and per-band gather indices to bounded vectors. It still converts and
  validates any original vector control as a whole before processing bands.
- Whole-vector conversion has its own capacity gap. With `2^59` Bool
  zero counts and an empty Bool source of shape `[2^59, 0]`, native copy's
  count list can grow to `2^59` Int64 entries. The staged reshape for
  conversion appends a trailing zero axis to the count-derived shape. The
  next capacity is `2^60` entries, even though the final data has zero atoms.
  The typed replay's `check_count_capacity` confirms this doubling for
  freshly copied power-of-two lists of length 1 through 512 when one
  element is appended. It does not allocate the large example.
- A joined prefix cannot exceed the native result extent. For same-dtype
  cells with equal trailing shapes, append builds the prefix with the same
  fresh-list, per-atom growth used by native copy. It therefore adds no
  signed capacity threshold for an individual output if the native list
  growth is representable. Logical byte representability alone gives a
  weaker bound. For example, `2^62 + 1` Bool atoms fit signed byte arithmetic
  but fresh-list doubling would reach `2^63` bytes. Session lookups also copy
  nouns, and multiple prefixes, source copies, and band buffers may coexist.
  For a scalar count of `2^62` and a one-element Bool vector, all individual
  result buffers are representable in signed byte arithmetic. At the append
  that reaches `2^62` atoms, the old prefix plus band already hold `2^62`
  atoms, so they and the new result account for at least `2^63` live bytes
  even before allowing for lookup copies or capacity slack.
- Native copy validates the final shape and byte count before materializing
  cells. For scalar count `Int.MAX` and source shape `[1, 2]`, native copy
  rejects shape overflow immediately. The staged forms attempt to materialize
  a large positive band before encountering the final extent restriction.
  The staged controls also use their own error diagnostics and validation
  order. The trial does not establish a full-language replacement, verb
  identity, or rank dispatch. The typed replay checks two cases in a host
  rank shell on the output-only form.

## Reproduce

From the repository root, the ledger parser bills each form at 26 distinct
meanings. This is the 24-leaf constructed-zero copy bill plus `MINUS/D`
and its Int64 band-width literal, either `3` or `576460752303423488`.
The unchanged-literal checked copy has 25 leaves. The bill counts each
repeated stage once and excludes the native result printed for comparison.

```sh
record=$(mktemp -d)
python3 -B tests/trials/primitive-basis/copy-segmented.py audit
python3 -B tests/trials/primitive-basis/copy-segmented.py emit > "$record/copy_segmented_recipe.mojo"
pixi run --locked mojo run --fp-mode contract=off -I src -I "$record" tests/trials/primitive-basis/copy-segmented.mojo
python3 -B tests/trials/primitive-basis/copy-segmented.py render-both > "$record/both.mojj"
python3 -B tests/trials/primitive-basis/copy-segmented.py render-both-wide > "$record/both-wide.mojj"
```

The replay uses the production typed Session evaluator and checks result
dtype, shape, and exact stored bits. Width-three tests exercise multiple
bands and boundary guards; the wide variant exercises its literal and
unrolling schedule on small nouns. The final offset is also tested directly
with three positions ending at `Int.MAX` and a subsequent empty band. No
physical allocation near the representability bounds is attempted.
