import GridAxes
import AxisDigits

/-!
The signed grid in
`tests/trials/primitive-basis/iota-digits.mojj`.

The input is the already-raveled list of signed axes. `offsets` models its
right fold with the appended scalar seed `[0]`. Each step computes its stride
from the actual length of the accumulated suffix, obtains its axis digits
from the constructive `AxisDigits.digits` fold, and ravels the shifted rows.
The resulting ordered list equals the GridAxes
native walk, and its length is the product of the absolute extents. These
claims include every zero placement and the scalar case (no axes).

The model uses unbounded integers and lists. A separate guard rejects
Int64.MIN before computing a result, even when another axis is zero.
Mojo evaluation, reshaping, allocation and machine arithmetic lie
outside the proof.
-/

namespace SignedGridFold

/-- Match the signed extent convention of the native grid model. -/
def orientation (axis : Int) : AxisDigits.Orientation :=
  if axis < 0 then .negative else .positive

/-- Grow the digits from a signed seed. -/
def signedDigits (axis : Int) : List Nat :=
  AxisDigits.digits (orientation axis) axis.natAbs

theorem signedDigits_length (axis : Int) :
    (signedDigits axis).length = axis.natAbs :=
  AxisDigits.digits_length _ _

theorem signedDigits_at (axis : Int) (i : Nat) (hi : i < axis.natAbs) :
    (signedDigits axis)[i]? = some (GridAxes.coordinate (GridAxes.signedAxis axis) i) := by
  by_cases h : axis < 0
  · simp only [signedDigits, orientation, h, ite_true]
    rw [AxisDigits.negative_at _ _ hi]
    simp [GridAxes.coordinate, GridAxes.signedAxis, h]
  · simp only [signedDigits, orientation, h, ite_false]
    rw [AxisDigits.positive_at _ _ hi]
    simp [GridAxes.coordinate, GridAxes.signedAxis, h]

theorem signedDigits_eq_coordinates (axis : Int) :
    signedDigits axis =
      (List.range axis.natAbs).map (GridAxes.coordinate (GridAxes.signedAxis axis)) := by
  apply List.ext_getElem?
  intro i
  by_cases hi : i < axis.natAbs
  · rw [signedDigits_at axis i hi, List.getElem?_map, List.getElem?_range hi]
    rfl
  · rw [List.getElem?_eq_none (by rw [signedDigits_length]; omega),
        List.getElem?_eq_none (by simp; omega)]

/-- The phrase multiplies each digit by the tally of its right argument. -/
theorem shiftedDigits_eq_contributions (axis : Int) (stride : Nat) :
    (signedDigits axis).map (fun digit => digit * stride) =
      GridAxes.contributions (GridAxes.signedAxis axis) stride := by
  rw [signedDigits_eq_coordinates, GridAxes.contributions_eq, List.map_map]
  simp [GridAxes.signedAxis, Function.comp_def, Nat.mul_comm]

/-- `ravel (((digits left) times (tally right)) (plus table) right)`. -/
def extendGrid (axis : Int) (suffix : List Nat) : List Nat :=
  let stride := suffix.length
  let bases := (signedDigits axis).map (fun digit => digit * stride)
  bases.flatMap (fun base => suffix.map (base + ·))

/-- Appending the scalar `0` and reducing right is foldr with seed `[0]`. -/
def offsets (axes : List Int) : List Nat :=
  axes.foldr extendGrid [0]

theorem extendGrid_eq_contributions (axis : Int) (suffix : List Nat) :
    extendGrid axis suffix =
      (GridAxes.contributions (GridAxes.signedAxis axis) suffix.length).flatMap
        (fun base => suffix.map (base + ·)) := by
  dsimp only [extendGrid]
  rw [shiftedDigits_eq_contributions]

/-- The accumulator's actual tally equals the suffix size needed by GridAxes. -/
theorem offsets_eq_grid (axes : List Int) :
    offsets axes = GridAxes.offsets (axes.map GridAxes.signedAxis) := by
  induction axes with
  | nil => rfl
  | cons axis rest ih =>
    have suffix_length : (offsets rest).length =
        GridAxes.size (rest.map GridAxes.signedAxis) := by
      rw [ih, GridAxes.offsets_eq_walk]
      simp
    change extendGrid axis (offsets rest) = _
    rw [extendGrid_eq_contributions, suffix_length, ih]
    rfl

/-- Exact flat offsets in order, for arbitrary signed axes, including zeros. -/
theorem offsets_eq_native_walk (axes : List Int) :
    offsets axes =
      (List.range (GridAxes.size (axes.map GridAxes.signedAxis))).map
        (fun flat => (GridAxes.walk (axes.map GridAxes.signedAxis) flat).index) := by
  rw [offsets_eq_grid, GridAxes.offsets_eq_walk]

theorem offsets_length (axes : List Int) :
    (offsets axes).length = GridAxes.size (axes.map GridAxes.signedAxis) := by
  rw [offsets_eq_native_walk]
  simp

theorem scalar : offsets [] = [0] := rfl

theorem extendGrid_empty (axis : Int) : extendGrid axis [] = [] := by
  simp [extendGrid]

theorem extendGrid_zero (suffix : List Nat) : extendGrid 0 suffix = [] := by
  simp [extendGrid, signedDigits, AxisDigits.zero]

/-- A zero anywhere annihilates the result, including after reversed axes. -/
theorem zero_axis_empty (axes : List Int) (hzero : 0 ∈ axes) : offsets axes = [] := by
  induction axes with
  | nil => simp at hzero
  | cons axis rest ih =>
    change extendGrid axis (offsets rest) = []
    rcases List.mem_cons.mp hzero with h | h
    · subst axis
      exact extendGrid_zero _
    · rw [ih h]
      exact extendGrid_empty _

/-- Apply the same eager Int64.MIN rejection as GridAxes.nativeGrid. -/
def guardedOffsets (axes : List Int) : Option (List Nat) :=
  if -(2^63) ∈ axes then none else some (offsets axes)

theorem guardedOffsets_eq_nativeGrid (axes : List Int) :
    guardedOffsets axes = GridAxes.nativeGrid axes := by
  simp only [guardedOffsets, GridAxes.nativeGrid, offsets_eq_native_walk]

theorem guardedOffsets_eq_iotaGrid (words : List RotateBits.Word) :
    guardedOffsets (words.map BitVec.toInt) = GridAxes.iotaGrid words := by
  rw [guardedOffsets_eq_nativeGrid, GridAxes.iotaGrid_eq]

/-- The zero output rule cannot mask a minimum-integer control error. -/
theorem minimum_rejected (axes : List Int) (hmin : -(2^63) ∈ axes) :
    guardedOffsets axes = none := by
  unfold guardedOffsets
  exact ite_eq_left hmin

end SignedGridFold

#print axioms SignedGridFold.signedDigits_length
#print axioms SignedGridFold.signedDigits_at
#print axioms SignedGridFold.signedDigits_eq_coordinates
#print axioms SignedGridFold.shiftedDigits_eq_contributions
#print axioms SignedGridFold.extendGrid_eq_contributions
#print axioms SignedGridFold.offsets_eq_grid
#print axioms SignedGridFold.offsets_eq_native_walk
#print axioms SignedGridFold.offsets_length
#print axioms SignedGridFold.scalar
#print axioms SignedGridFold.extendGrid_empty
#print axioms SignedGridFold.extendGrid_zero
#print axioms SignedGridFold.zero_axis_empty
#print axioms SignedGridFold.guardedOffsets_eq_nativeGrid
#print axioms SignedGridFold.guardedOffsets_eq_iotaGrid
#print axioms SignedGridFold.minimum_rejected
