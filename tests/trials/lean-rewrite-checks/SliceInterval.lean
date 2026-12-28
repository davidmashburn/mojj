import Init

/-!
Model of the final-axis interval in src/mojj/arrays.mojo::_sliced.

An output coordinate x reads source coordinate x + offset. The implementation
starts with fill, intersects the output interval [0, outputWidth) with source
validity, and copies a single span when its count is positive.

Atoms are arbitrary. copySpan models the pointwise effect of _copy_span or
_write_block on an owned row. This does not prove the mutable Mojo span API,
shape validation, storage layout, machine-Int overflow freedom, dtype conversion,
scalar promotion, allocation, or the outer-axis loop. Int here is unbounded.
-/

namespace SliceInterval

universe u

def left (offset : Int) : Int := max 0 (-offset)

def stop (inputWidth outputWidth offset : Int) : Int :=
  min outputWidth (inputWidth - offset)

def count (inputWidth outputWidth offset : Int) : Int :=
  stop inputWidth outputWidth offset - left offset

def copySpan {α : Type u} (source initial : Int → α)
    (sourceStart destStart copied x : Int) : α :=
  if destStart ≤ x ∧ x < destStart + copied then
    source (sourceStart + (x - destStart))
  else initial x

def slice {α : Type u} (source : Int → α) (fill : α)
    (inputWidth outputWidth offset x : Int) : α :=
  if count inputWidth outputWidth offset ≤ 0 then fill else
    copySpan source (fun _ => fill) (left offset + offset) (left offset)
      (count inputWidth outputWidth offset) x

-- The span predicate and coordinate predicate are proved independently of atoms.
theorem interval_iff (inputWidth outputWidth offset x : Int) :
    (left offset ≤ x ∧
      x < left offset + count inputWidth outputWidth offset) ↔
    (0 ≤ x ∧ x < outputWidth ∧
      0 ≤ x + offset ∧ x + offset < inputWidth) := by
  simp only [left, stop, count]
  omega

theorem copy_bounds (inputWidth outputWidth offset : Int) :
    0 ≤ left offset ∧
    left offset + count inputWidth outputWidth offset ≤ outputWidth ∧
    0 ≤ left offset + offset ∧
    left offset + offset + count inputWidth outputWidth offset ≤ inputWidth := by
  simp only [left, stop, count]
  omega

theorem positive_count_iff (inputWidth outputWidth offset : Int) :
    0 < count inputWidth outputWidth offset ↔
    ∃ x : Int, 0 ≤ x ∧ x < outputWidth ∧
      0 ≤ x + offset ∧ x + offset < inputWidth := by
  constructor
  · intro h
    refine ⟨left offset, (interval_iff _ _ _ _).mp ?_⟩
    exact ⟨Int.le_refl _, by omega⟩
  · intro ⟨x, hx⟩
    have h := (interval_iff _ _ _ _).mpr hx
    omega

theorem source_coordinate (offset x : Int) :
    left offset + offset + (x - left offset) = x + offset := by
  omega

theorem negative_offset_start (offset : Int) (h : offset < 0) :
    left offset = -offset ∧ left offset + offset = 0 := by
  simp only [left]
  omega

theorem slice_eq_coordinate {α : Type u} (source : Int → α) (fill : α)
    (inputWidth outputWidth offset x : Int)
    (hx : 0 ≤ x ∧ x < outputWidth) :
    slice source fill inputWidth outputWidth offset x =
      if 0 ≤ x + offset ∧ x + offset < inputWidth
      then source (x + offset) else fill := by
  have hi := interval_iff inputWidth outputWidth offset x
  by_cases hcount : count inputWidth outputWidth offset ≤ 0
  · have hs : ¬(0 ≤ x + offset ∧ x + offset < inputWidth) := by
      intro hs
      have hc := hi.mpr ⟨hx.1, hx.2, hs⟩
      omega
    simp only [slice, ite_eq_left hcount, ite_eq_right hs]
  · have hs :
        (left offset ≤ x ∧
          x < left offset + count inputWidth outputWidth offset) ↔
        (0 ≤ x + offset ∧ x + offset < inputWidth) := by
      omega
    simp only [slice, ite_eq_right hcount, copySpan, source_coordinate, hs]

theorem slice_copies {α : Type u} (source : Int → α) (fill : α)
    (inputWidth outputWidth offset x : Int)
    (hx : 0 ≤ x ∧ x < outputWidth)
    (hs : 0 ≤ x + offset ∧ x + offset < inputWidth) :
    slice source fill inputWidth outputWidth offset x = source (x + offset) := by
  rw [slice_eq_coordinate source fill inputWidth outputWidth offset x hx, ite_eq_left hs]

theorem slice_fills {α : Type u} (source : Int → α) (fill : α)
    (inputWidth outputWidth offset x : Int)
    (hx : 0 ≤ x ∧ x < outputWidth)
    (hs : ¬(0 ≤ x + offset ∧ x + offset < inputWidth)) :
    slice source fill inputWidth outputWidth offset x = fill := by
  rw [slice_eq_coordinate source fill inputWidth outputWidth offset x hx, ite_eq_right hs]

theorem slice_of_nonpositive_count {α : Type u} (source : Int → α) (fill : α)
    (inputWidth outputWidth offset x : Int)
    (h : count inputWidth outputWidth offset ≤ 0) :
    slice source fill inputWidth outputWidth offset x = fill := by
  simp only [slice, ite_eq_left h]

theorem disjoint_count (inputWidth outputWidth offset : Int)
    (h : inputWidth ≤ offset ∨ outputWidth + offset ≤ 0 ∨
      inputWidth = 0 ∨ outputWidth = 0) :
    count inputWidth outputWidth offset ≤ 0 := by
  simp only [count, stop, left]
  omega

theorem slice_disjoint {α : Type u} (source : Int → α) (fill : α)
    (inputWidth outputWidth offset x : Int)
    (h : inputWidth ≤ offset ∨ outputWidth + offset ≤ 0) :
    slice source fill inputWidth outputWidth offset x = fill := by
  apply slice_of_nonpositive_count
  exact disjoint_count _ _ _ (by omega)

theorem slice_empty_output {α : Type u} (source : Int → α) (fill : α)
    (inputWidth offset x : Int) :
    slice source fill inputWidth 0 offset x = fill := by
  apply slice_of_nonpositive_count
  exact disjoint_count _ _ _ (Or.inr (Or.inr (Or.inr rfl)))

theorem slice_empty_input {α : Type u} (source : Int → α) (fill : α)
    (outputWidth offset x : Int) :
    slice source fill 0 outputWidth offset x = fill := by
  apply slice_of_nonpositive_count
  exact disjoint_count _ _ _ (Or.inr (Or.inr (Or.inl rfl)))

end SliceInterval

#print axioms SliceInterval.interval_iff
#print axioms SliceInterval.copy_bounds
#print axioms SliceInterval.positive_count_iff
#print axioms SliceInterval.source_coordinate
#print axioms SliceInterval.negative_offset_start
#print axioms SliceInterval.slice_eq_coordinate
#print axioms SliceInterval.slice_copies
#print axioms SliceInterval.slice_fills
#print axioms SliceInterval.slice_of_nonpositive_count
#print axioms SliceInterval.disjoint_count
#print axioms SliceInterval.slice_disjoint
#print axioms SliceInterval.slice_empty_output
#print axioms SliceInterval.slice_empty_input
