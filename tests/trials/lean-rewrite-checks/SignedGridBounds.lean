import SignedGridFold

/-!
The signed iota guard reads axes from the front, but the reference fold
builds grids from the back. A product bound alone fails for [0, huge].
Requiring every width to be positive bounds every trailing grid as well.

The two parameters model the per-axis and grid limits in _fits_iota_fold.
This checks the arithmetic on accepted controls. It does not model storage
layout, available memory, the parser or the generated machine code.
-/

namespace SignedGridBounds

open SignedGridFold

def cells (axes : List Int) : Nat :=
  GridAxes.size (axes.map GridAxes.signedAxis)

/-- Check both signed limits before taking the magnitude. -/
def allowed (width : Nat) (x : Int) : Prop :=
  x ≠ 0 ∧ -(width : Int) ≤ x ∧ x ≤ (width : Int)

/-- The division test precedes each multiplication, starting at prefix 1. -/
def fits (width limit : Nat) : List Int → Nat → Prop
  | [], _ => True
  | x :: xs, acc =>
    allowed width x ∧ acc ≤ limit / x.natAbs ∧
      fits width limit xs (acc * x.natAbs)

theorem allowed_iff (width : Nat) (x : Int) :
    allowed width x ↔ 0 < x.natAbs ∧ x.natAbs ≤ width := by
  unfold allowed
  omega

theorem cells_cons (x : Int) (xs : List Int) :
    cells (x :: xs) = cells xs * x.natAbs := rfl

/-- The guard checks every width and bounds the product including the prefix. -/
theorem fits_bounds (width limit : Nat) (axes : List Int) (acc : Nat)
    (ha : acc ≤ limit) (ok : fits width limit axes acc) :
    (∀ x ∈ axes, allowed width x) ∧ acc * cells axes ≤ limit := by
  induction axes generalizing acc with
  | nil => simp [cells, GridAxes.size, ha]
  | cons x xs ih =>
    obtain ⟨valid, room, rest⟩ := ok
    have positive := ((allowed_iff width x).mp valid).1
    have product := (Nat.le_div_iff_mul_le positive).mp room
    obtain ⟨tail, bound⟩ := ih _ product rest
    refine ⟨List.forall_mem_cons.mpr ⟨valid, tail⟩, ?_⟩
    rw [cells_cons, Nat.mul_comm (cells xs), ← Nat.mul_assoc]
    exact bound

theorem positive_cells (width : Nat) (axes : List Int)
    (valid : ∀ x ∈ axes, allowed width x) : 0 < cells axes := by
  induction axes with
  | nil => exact Nat.zero_lt_one
  | cons x xs ih =>
    obtain ⟨hv, rest⟩ := List.forall_mem_cons.mp valid
    exact Nat.mul_pos (ih rest) ((allowed_iff width x).mp hv).1

/-- The division test introduces no extra rejections. -/
theorem fits_of_bounds (width limit : Nat) (axes : List Int) (acc : Nat)
    (valid : ∀ x ∈ axes, allowed width x) (bound : acc * cells axes ≤ limit) :
    fits width limit axes acc := by
  induction axes generalizing acc with
  | nil => trivial
  | cons x xs ih =>
    obtain ⟨hv, rest⟩ := List.forall_mem_cons.mp valid
    rw [cells_cons, Nat.mul_comm (cells xs), ← Nat.mul_assoc] at bound
    refine ⟨hv, ?_, ih _ rest bound⟩
    apply (Nat.le_div_iff_mul_le ((allowed_iff width x).mp hv).1).mpr
    exact Nat.le_trans (Nat.le_mul_of_pos_right _ (positive_cells width xs rest)) bound

theorem offset_lt (axes : List Int) (i : Nat) (h : i ∈ offsets axes) :
    i < cells axes := by
  rw [offsets_eq_grid] at h
  exact List.mem_range.mp ((GridAxes.visits_once _).mem_iff.mp h)

/-- Every step includes the entire digit list, its row bases and all row sums. -/
def safe (width limit : Nat) : List Int → Prop
  | [] => 1 ≤ limit
  | x :: xs =>
      safe width limit xs ∧ cells (x :: xs) ≤ limit ∧
      (∀ k ≤ x.natAbs, ∀ v ∈ AxisDigits.grow
        (AxisDigits.seed (orientation x) x.natAbs) k,
        -(width : Int) ≤ v ∧ v ≤ (width : Int)) ∧
      (∀ d ∈ signedDigits x, d * (offsets xs).length < limit ∧
        ∀ i ∈ offsets xs, d * (offsets xs).length + i < limit)

theorem suffix_safe (width limit : Nat) (axes : List Int)
    (valid : ∀ x ∈ axes, allowed width x) (bound : cells axes ≤ limit) :
    safe width limit axes := by
  induction axes with
  | nil => exact bound
  | cons x xs ih =>
    obtain ⟨hv, rest⟩ := List.forall_mem_cons.mp valid
    obtain ⟨pos, small⟩ := (allowed_iff width x).mp hv
    have tail : cells xs ≤ limit :=
      Nat.le_trans (Nat.le_mul_of_pos_right (cells xs) pos) bound
    refine ⟨ih rest tail, bound, ?_, ?_⟩
    · intro k hk v hv'
      exact AxisDigits.bounded_intermediates (orientation x) x.natAbs k width
        (by omega) small hk v hv'
    · intro d hd
      have sums : ∀ i ∈ offsets xs, d * (offsets xs).length + i < limit := by
        intro i hi
        apply Nat.lt_of_lt_of_le _ bound
        apply offset_lt
        apply List.mem_flatMap.mpr
        exact ⟨_, List.mem_map.mpr ⟨d, hd, rfl⟩, List.mem_map.mpr ⟨i, hi, rfl⟩⟩
      have zero : 0 ∈ offsets xs := by
        rw [offsets_eq_grid]
        exact (GridAxes.visits_once _).mem_iff.mpr (List.mem_range.mpr (positive_cells width xs rest))
      exact ⟨sums 0 zero, sums⟩

theorem guard_safe (width limit : Nat) (axes : List Int)
    (room : 1 ≤ limit) (ok : fits width limit axes 1) :
    safe width limit axes := by
  obtain ⟨valid, bound⟩ := fits_bounds width limit axes 1 room ok
  exact suffix_safe width limit axes valid (by simpa using bound)

end SignedGridBounds

#print axioms SignedGridBounds.allowed_iff
#print axioms SignedGridBounds.cells_cons
#print axioms SignedGridBounds.fits_bounds
#print axioms SignedGridBounds.positive_cells
#print axioms SignedGridBounds.fits_of_bounds
#print axioms SignedGridBounds.offset_lt
#print axioms SignedGridBounds.suffix_safe
#print axioms SignedGridBounds.guard_safe
