# Simultaneous signed axis-list moves

[The staged phrase](moveaxis-list.mojj) takes a dense owned Bool, Int64 or
Float64 `source` noun and equal-length **Int64 vectors** `sources` and
`destinations`. It constructs the permutation in Mojj, then applies dyadic
`transpose`. Every source axis is placed at its paired final destination;
unmoved axes retain their original relative order. This addresses the
simultaneous-list question in row 7 of [the backlog](derivation-backlog.md).
It uses existing words, without a host-supplied permutation or runtime changes.

## Read the stages

```text
axisRange is iota shape shape source
normalSources is sources gather axisRange
normalDestinations is destinations gather axisRange
sourceCounts is plus insert normalSources (equal table) axisRange
destinationCounts is plus insert normalDestinations (equal table) axisRange
controlsOK is (times insert (sourceCounts append destinationCounts) less_equal 1) times (times insert (shape sources) equal shape destinations)
checkedAxes is axisRange plus (1 minus controlsOK) gather 0
unmovedAxes is (0 equal sourceCounts) copy axisRange
freePlaces is (0 equal destinationCounts) copy axisRange
placedAxes is normalSources append unmovedAxes
places is normalDestinations append freePlaces
axisOrder is plus insert placedAxes times places (equal table) checkedAxes
derived is axisOrder transpose source
```

`axisRange` constructs `0..rank-1` from the source. Gathering from it
normalizes signed indices in `[-rank, rank)` and rejects others. The two
equality tables count each normalized axis's occurrences. `controlsOK`
requires counts at most one and equal vector lengths. On success,
`(1 minus controlsOK) gather 0` yields zero; on failure it attempts index one
into an atom and raises. Adding that checked zero to `axisRange` makes
validation a dependency of the result, including for sources with no atoms.
Signed aliases of the same axis are duplicates too.

`copy` selects the zero-count source axes and destination places, both in
ascending order. Pairing these lists fills every destination gap while
preserving unmoved-axis order. Appending the original move pairs produces
`placedAxes` and `places`: each entry names an axis and its final position.
The last equality table has one column per output position. Prefix shape
agreement extends each axis value over its row; summing rows reads off the
axis assigned to each position. No sorting or sequential single-axis move is
involved.

For rank four, sources `0 1` and destinations `2 3` yield `2 3 0 1`.
Sequentially moving the two named axes can instead yield `2 0 3 1`.
At rank six, sources `0 4` and destinations `2 0` yield `4 1 0 2 3 5`:
unmoved axes `1 2 3 5` retain their order despite the unsorted destinations.
Reordering both control lists together leaves the result unchanged.

Empty control vectors produce the identity permutation at every tested rank,
including rank zero. An empty shape vector describes a scalar, so only two
empty control vectors are valid there. Zero extents do not bypass validation.
All intermediate axis vectors and the final permutation retain Int64 storage,
including empty vectors.

These are **thirteen staged noun assignments**, not a single expanded verb.
The [native replay](moveaxis-list.mojo) uses `Session` and compile-time
`evaluate["the exact sentence"]` at every stage. It supplies only the three
input nouns. The [audit/CLI checker](moveaxis-list.py) asserts exact sentence
parity across all eleven CLI blocks, the native candidate, and this note.
No host arithmetic contributes to candidate intermediates. Staging avoids
needing a large alias expansion within the parser's per-expression node limit.

## Billed meanings

Under [the counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md), this
construction has a **fifteen-leaf upper bound for the measured fragment**:

| Billed meaning | Role |
| --- | --- |
| monadic `shape` | Observe rank and control-vector lengths |
| monadic `iota` | Construct axes |
| dyadic `gather` | Normalize signed axes and force validation |
| dyadic `equal` | Axis incidence tables and length equality |
| dyadic `plus` | Count incidences, read off axes, add checked zero |
| dyadic `times` | Combine checks and weight incidence rows |
| dyadic `less_equal` | Require at most one occurrence per axis |
| dyadic `minus` | Turn failed validation into an invalid gather |
| dyadic `copy` | Select unmoved axes and unfilled places |
| dyadic `append` | Concatenate counts and axis/place pairs |
| dyadic `transpose` | Apply the constructed permutation |
| `insert` modifier | Sum rows and combine checks |
| `table` modifier | Build equality tables |
| Bool literal `0` | Zero-count selection and validation atom |
| Bool literal `1` | Unique-count bound and validation index |

Repeated meanings bill once. Bindings, application and grouping are free.
Fixture construction, independent expected permutations, the typed oracle,
and host assertions are excluded. The phrase still depends on `transpose`;
this is not a gather-only derivation, whole-API equivalence, or minimality
proof. No optimization or performance claim is made.

## Verified domain and evidence

Verified across 2026-12-11–12 against base
`1adc5047b97f7d3d547b20d4e7492f8bde7006e0` plus these four new trial files,
with the pinned **Mojo 1.1.0 (`8189361e`)**, on macOS arm64.

The focused native replay exited **0**:

```text
Confirmed two shape-admission differences outside the equivalence grid
Valid: 64692 ; inputs: 147 ; empty: 26106 ; no moves: 132
Simultaneous: 61482 ; with >=2 unmoved: 3918 ; negative controls: 45699
Coordinate atoms: 668757 ; inverse cases: 64692 ; paired invalid rejections: 606
Exact dtype/shape/storage and Float64 bits; source/control inputs unchanged
```

The precise valid fixture domain is:

- Every shape of ranks **0–3**, with every extent in **`0..2`**: 40 shapes.
  For every dtype, every ordered distinct source list and destination list of
  equal length `0..rank` is tested with three sign representations: all
  positive, all negative, and alternating signs across the concatenated pair.
  Empty lists use one representation. This is not every independent sign
  combination on this shape grid.
- Rank-four shapes **`[2,3,2,3]`, `[2,0,3,1]`, `[1,1,1,1]`**, with every
  ordered pair of distinct equal-length lists and the same sign variants.
  Full-axis permutations, identities, crossing moves and partial placements
  are included.
- Shape **`[2,3,4]`**, all ordered distinct equal-length lists and **every
  independent sign combination** of every source/destination entry.
- Five explicit order witnesses on all-two shapes at ranks **4, 5 and 6**,
  each checked in both pair-list orders and all three dtypes:

| Rank | Sources | Destinations | Expected output axis order |
| --- | --- | --- | --- |
| 4 | `0 1` | `2 3` | `2 3 0 1` |
| 5 | `3 0` | `0 3` | `3 1 2 0 4` |
| 6 | `0 4` | `2 0` | `4 1 0 2 3 5` |
| 6 | `_2 1` | `1 _2` | `0 4 2 3 1 5` |
| 5 | `4 0 2` | `1 3 0` | `2 4 1 0 3` |

There are **147 valid fixture instances**, representing **141 distinct input
nouns** (47 shapes × 3 dtypes); the repeated all-two rank-five and rank-six
sources support different witnesses. Each of **64,692 forward cases** checks
the actual candidate order, typed `numpy_moveaxis(source, List[Int], List[Int])`,
and an independent output-coordinate oracle. The order oracle removes moved
axes, then inserts them in ascending destination order; it shares neither
the candidate's equality-table construction nor the typed API's scatter into
holes. Coordinate decoding/re-encoding calls no transpose or gather.
The 668,757 count is **forward coordinate atom comparisons**, not distinct
input atoms. Another 64,692 candidate calls verify simultaneous inverses.
A case is one supplied signed pair of control lists on one typed source;
different cases can yield the same permutation. The 61,482 simultaneous cases
have list length at least two, including identities; 3,918 of those leave at
least two axes unmoved. There are 26,106 zero-atom cases, 132 empty-list cases,
and 45,699 cases with at least one negative control. These coverage counts
overlap.

Checks require exact dtype, rank, shape, homogeneous storage and Float64 atom
bits. Fixtures include Int64 limits and values beyond exact Float64 integer
precision, both floating zeros, infinities, signed quiet NaN payloads, a
signalling NaN and a subnormal. Source and control inputs remain unchanged.
Empty and singleton shapes additionally check the complete axis order,
because their data alone cannot discriminate all permutations.

The **606 paired invalid rejections** use all three dtypes, ranks 0–4, all-two
shapes and (at positive rank) all-zero shapes. They cover both list-length
mismatch directions; out-of-range values `rank`, `-rank-1`, `Int.MIN`,
`Int.MAX` in either list (also later entries); source duplicates, destination
ties, duplicates in both lists, signed duplicates after normalization, and
too-long lists. Every candidate rejects with `gather index out of range`;
the typed API reports its length/range/distinctness diagnostic. Diagnostic
equivalence is not claimed. No unexpected failure occurred in this domain.

The focused audit and **actual CLI** checker both exited **0**:

```text
Exact parity: 11 CLI blocks, 13 staged sentences, native replay and note; 15 billed meanings
Independent census: 64692 forward cases, 668757 coordinate atoms, 606 invalid controls; 47 distinct valid shapes
Mojo 1.1.0 (8189361e)
Actual CLI: 11 fixtures, 22 matching displays; 22 controls, 4 accepted and 18 rejected
```

The CLI displays compare the complete staged result against fixed independent
axis-order witnesses or the unchanged source. Fixtures include simultaneous
placements, preserved unmoved order, mixed signs, identities, all three dtypes,
empty control lists, scalars and zero extents. The four accepted validation
controls include signed axes, a scalar with empty lists, and empty data with
empty/nonempty lists. The eighteen rejected controls cover duplicate sources,
destination ties, signed aliases, length mismatches, out-of-range entries,
and invalid controls on empty data or scalars. Each checks the exact first
failing gate; it does not continue the candidate with stale bindings.
These are bounded CLI witnesses, not a replay of all native cases through
the CLI. Display equality alone does not establish storage dtype or Float64
bit equality; those claims rely on the native replay.

An initial single-session run of all eleven blocks was stopped after more
than eleven minutes of CPU-bound REPL compilation. Seven matching display
pairs had printed; that interrupted run did not complete its aggregate check.
The standard primitive-basis suite runs one representative rank-four move from
`moveaxis-list.mojj`. The focused checker reuses those authored stages for
all eleven fixtures, running each in a fresh session.

## Reproduce

From the checkout root, with the pinned Pixi environment installed:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/moveaxis-list.mojo
python3 tests/trials/primitive-basis/moveaxis-list.py --cli
```

The second command audits sentence/leaf parity, runs all eleven single-block
programs through the existing runner with `DERIVED_CHECK=1`, and
exercises validation controls through the actual `bin/mojj run -`. It neither
runs `boolean.py` nor other trials. Each valid block gets a fresh CLI session;
control batches contain at most three cases. At most three sessions run at
once, with a 300-second deadline and process-group cleanup for each batch.
This bounds the REPL's growing collection of compiled sentence templates.

An already installed pinned environment can be reused without creating a
checkout environment. Set `moveaxis_prefix` to its **environment directory**
(the directory containing `bin/mojo` and `share/max`):

```sh
MODULAR_HOME="$moveaxis_prefix/share/max" "$moveaxis_prefix/bin/mojo" run --fp-mode contract=off -I src tests/trials/primitive-basis/moveaxis-list.mojo
python3 tests/trials/primitive-basis/moveaxis-list.py --cli --mojo-prefix "$moveaxis_prefix"
```

That option creates and removes a narrow temporary launcher for the CLI's
`pixi run mojo` invocation. It changes only compiler launch; the actual CLI,
parser, session and source imports still come from this checkout. The local
run used this shared-environment form. Crashpad reported a missing reporting
handler in native runs; compilation, evaluation and assertions succeeded.

## Limits and known admission differences

Two direct probes are deliberately outside the equivalence domain:

1. For Float64 empty shape `[0, 2^60]`, sources `[0,1]` and destinations
   `[1,0]`, the phrase returns empty `[2^60,0]`; the typed API rejects with
   `shape byte count overflows Int`.
2. For Int64 shape with 65 singleton axes, simultaneous axes `[0,64]` to
   `[64,0]` produce the asserted axis order and preserved noun; the typed API
   rejects with `supports at most 64 dimensions`.

These are acceptance mismatches, so whole-domain equivalence is false.
Confidence is high for the enumerated fragment, based on exact staged
expression replay and independent order/coordinate checks. A failing replay
case or sentence-parity audit would change that conclusion.
Other ranks/shapes/atom values, malformed nouns, non-vector or non-Int64
controls, views, resource/overflow boundaries beyond the two probes, and
performance remain unverified. Core suites, broad primitive-basis suites,
`pixi run test`, `pixi run demo` and `pixi run package-smoke` were skipped:
the changes cover the trial and its backlog entry.
