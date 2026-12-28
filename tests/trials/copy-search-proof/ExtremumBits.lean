import FirstExtremum
import FloatInsertion

/-!
Binary64 argmin/argmax: connect the `nanFirst`, `argOrder`, `chooseEntry`
and head-seeded `winner` wiring in `constructive/arrays.sk` to the generic
first-extremum proof. The native reference uses `Extrema.less` (numeric
sign/magnitude order, with signed zeros tied) and the NaN early-exit scan.

`zipIdx` models `zipWith entry atoms (iota atoms)`. The selected payload is
the actual first optimal position, including tied zeros and arbitrary NaN
encodings. The list-bit comparator is connected for length-64 atoms, and
decoding its complete selected row agrees with the native scan model.

These are pure list/bit-model proofs. Source-to-model correspondence is
manually inspected; Scott/SK execution, native Float64 bitcasts/comparisons,
signaling/quieting and exception flags, shape/axis traversal, validation,
and the Nat-to-Int64 `entryIndex` encoding remain outside this proof.
-/
namespace ExtremumBits

open FloatStep (Bits mag)
open Extrema (nan)
open FirstExtremum (choose winner earlyExit FirstOptimal)
open Insertion (StrictWeakOrder)

inductive Direction where
  | minimum
  | maximum

/-- `unchanged` and `swap` in the S/K `argOrder`. -/
def directed {Key : Type} (direction : Direction) (less : Key → Key → Bool)
    (x y : Key) : Bool :=
  match direction with
  | .minimum => less x y
  | .maximum => less y x

/-- Literal S/K `nanFirst` branch order: an incumbent NaN keeps its row. -/
def before (direction : Direction) (x y : Bits) : Bool :=
  if nan y then false else if nan x then true
  else directed direction FloatInsertion.before x y

theorem before_nanFirst (direction : Direction) :
    before direction = FirstExtremum.nanFirst nan
      (directed direction FloatInsertion.before) := by
  funext x y
  cases hx : nan x <;> cases hy : nan y <;>
    simp [before, FirstExtremum.nanFirst, hx, hy]

/-- Once NaNs are handled, the constructive order is native numeric order. -/
theorem before_native (direction : Direction) :
    before direction = FirstExtremum.nanFirst nan
      (directed direction Extrema.less) := by
  funext x y
  cases direction <;> cases hx : nan x <;> cases hy : nan y <;>
    simp [before, FirstExtremum.nanFirst, directed,
      FloatInsertion.before_reference, FloatInsertion.reference, hx, hy]

theorem strict_order (direction : Direction) : StrictWeakOrder (before direction) := by
  rw [before_nanFirst]
  apply FirstExtremum.nanFirst_strict_weak_order
  cases direction with
  | minimum => exact FloatInsertion.strict_order
  | maximum =>
    exact FirstExtremum.reverse_strict_weak_order
      FloatInsertion.before FloatInsertion.strict_order

/-- The native early-exit scan and S/K full fold preserve the same tagged row. -/
theorem native_eq_constructive {Payload : Type} (direction : Direction)
    (head : Bits × Payload) (tail : List (Bits × Payload)) :
    earlyExit nan (directed direction Extrema.less) head tail =
      winner (before direction) head tail := by
  rw [FirstExtremum.earlyExit_eq_winner, ← before_native]

/-- An explicit position specification: every earlier row is strictly worse,
and no later row is strictly better. The payload equals that prefix's length. -/
def FirstIndex {Key : Type} (less : Key → Key → Bool)
    (selected : Key × Nat) (keys : List Key) : Prop :=
  ∃ priorKeys suffix, keys = priorKeys ++ selected.1 :: suffix ∧
    selected.2 = priorKeys.length ∧
    (∀ key ∈ priorKeys, less selected.1 key) ∧
    (∀ key ∈ suffix, ¬less key selected.1)

/-- Projecting a first optimal `zipIdx` row makes its payload a first index. -/
theorem firstIndex_of_zipIdx {Key : Type} (less : Key → Key → Bool)
    (selected : Key × Nat) (keys : List Key)
    (first : FirstOptimal less selected keys.zipIdx) :
    FirstIndex less selected keys := by
  obtain ⟨priorRows, suffix, split, earlier, later⟩ := first
  have selectedAt : keys.zipIdx[priorRows.length]? = some selected := by
    rw [split]
    simp
  obtain ⟨bound, selectedAt⟩ := List.getElem?_eq_some_iff.mp selectedAt
  have position : priorRows.length = selected.2 := by
    have same := congrArg Prod.snd selectedAt
    simpa using same
  refine ⟨priorRows.map Prod.fst, suffix.map Prod.fst, ?_, ?_, ?_, ?_⟩
  · have mapped := congrArg (List.map Prod.fst) split
    simpa using mapped
  · simpa using position.symm
  · intro key member
    obtain ⟨row, rowMember, rfl⟩ := List.mem_map.mp member
    exact earlier row rowMember
  · intro key member
    obtain ⟨row, rowMember, rfl⟩ := List.mem_map.mp member
    exact later row rowMember

theorem constructive_first_index (direction : Direction) (head : Bits)
    (tail : List Bits) :
    FirstIndex (before direction)
      (winner (before direction) (head, 0) (tail.zipIdx 1)) (head :: tail) := by
  apply firstIndex_of_zipIdx
  exact FirstExtremum.winner_first_optimal (before direction) (strict_order direction)
    (head, 0) (tail.zipIdx 1)

theorem native_first_index (direction : Direction) (head : Bits) (tail : List Bits) :
    FirstIndex (before direction)
      (earlyExit nan (directed direction Extrema.less) (head, 0) (tail.zipIdx 1))
      (head :: tail) := by
  rw [native_eq_constructive]
  exact constructive_first_index direction head tail

/-- Both signed zeros belong to the same tie class in both directions. -/
theorem zeros_tie (direction : Direction) (x y : Bits)
    (hx : mag x = 0) (hy : mag y = 0) : before direction x y = false := by
  have nx := (FloatStep.not_nan x).mpr (show mag x ≤ 9218868437227405312 by omega)
  have ny := (FloatStep.not_nan y).mpr (show mag y ≤ 9218868437227405312 by omega)
  rw [before_native]
  cases direction <;>
    simp [FirstExtremum.nanFirst, directed, nx, ny, FloatStep.less_fields, hx, hy]

/-- A first NaN keeps its complete original row; later NaN payloads cannot win. -/
theorem first_nan {Payload : Type} (direction : Direction)
    (priorRows : List (Bits × Payload)) (selected : Bits × Payload)
    (suffix : List (Bits × Payload))
    (finite : ∀ row ∈ priorRows, ¬nan row.1) (isNaN : nan selected.1) :
    FirstExtremum.reduce (before direction) (priorRows ++ selected :: suffix) =
      some selected := by
  rw [before_nanFirst]
  exact FirstExtremum.reduce_first_nan nan _ priorRows selected suffix finite isNaN

namespace Constructive

open FloatPredicates.Constructive (decode floatIsnan)

/-- Fixed-width low-first bit lists, as required by the imported decoder proof. -/
abbrev Atom := { bits : List Bool // bits.length = 64 }

def before (direction : Direction) (x y : Atom) : Bool :=
  if floatIsnan y.val then false else if floatIsnan x.val then true
  else directed direction FloatInsertion.listBefore x.val y.val

theorem before_decode (direction : Direction) (x y : Atom) :
    before direction x y = ExtremumBits.before direction (decode x.val) (decode y.val) := by
  rw [before, ExtremumBits.before, FloatOrder.Constructive.isnan_model x.val x.property,
    FloatOrder.Constructive.isnan_model y.val y.property]
  cases direction <;> simp [directed, FloatInsertion.list_before,
    x.property, y.property]

theorem strict_order (direction : Direction) : StrictWeakOrder (before direction) := by
  constructor
  · intro x y
    simpa only [before_decode] using (ExtremumBits.strict_order direction).asymmetric
      (decode x.val) (decode y.val)
  · intro x y z
    simpa only [before_decode] using (ExtremumBits.strict_order direction).negative_transitive
      (decode x.val) (decode y.val) (decode z.val)

theorem first_index (direction : Direction) (head : Atom) (tail : List Atom) :
    FirstIndex (before direction)
      (winner (before direction) (head, 0) (tail.zipIdx 1)) (head :: tail) := by
  apply firstIndex_of_zipIdx
  exact FirstExtremum.winner_first_optimal (before direction) (strict_order direction)
    (head, 0) (tail.zipIdx 1)

def decodeRow {Payload : Type} (row : Atom × Payload) : Bits × Payload :=
  (decode row.1.val, row.2)

theorem decode_choose {Payload : Type} (direction : Direction)
    (current next : Atom × Payload) :
    decodeRow (choose (before direction) current next) =
      choose (ExtremumBits.before direction) (decodeRow current) (decodeRow next) := by
  simp only [choose, before_decode, decodeRow]
  split <;> simp_all

theorem decode_winner {Payload : Type} (direction : Direction)
    (head : Atom × Payload) (tail : List (Atom × Payload)) :
    decodeRow (winner (before direction) head tail) =
      winner (ExtremumBits.before direction) (decodeRow head) (tail.map decodeRow) := by
  induction tail generalizing head with
  | nil => rfl
  | cons next tail ih =>
    simpa only [winner, List.foldl_cons, List.map_cons, decode_choose] using
      ih (choose (before direction) head next)

/-- The list-bit fold and native scan model return the same bits and payload. -/
theorem decode_eq_native {Payload : Type} (direction : Direction)
    (head : Atom × Payload) (tail : List (Atom × Payload)) :
    decodeRow (winner (before direction) head tail) =
      earlyExit nan (directed direction Extrema.less) (decodeRow head) (tail.map decodeRow) := by
  rw [decode_winner, native_eq_constructive]

end Constructive

#print axioms before_native
#print axioms constructive_first_index
#print axioms native_first_index
#print axioms zeros_tie
#print axioms first_nan
#print axioms Constructive.before_decode
#print axioms Constructive.first_index
#print axioms Constructive.decode_eq_native

end ExtremumBits
