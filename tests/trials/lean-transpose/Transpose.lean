import Std

/-! Exact natural-number model of primitive-basis/transpose.mojj.

`outRow` models mathematical floor division, NOT Mojj's Float64 divide
followed by tolerant floor. See README.md for that correspondence obligation.
Shape and list-length laws are separate from laws quantified over valid sites.
-/
namespace TransposeTrial

def sourceShape (h w : Nat) : List Nat := [h, w]
def outShape (h w : Nat) : List Nat := (sourceShape h w).reverse
def shapeSize (dims : List Nat) : Nat := dims.foldl (· * ·) 1
def sites (h w : Nat) : List Nat := List.range (shapeSize (outShape h w))
def outWidth (h w : Nat) : Nat := (outShape h w).getLast!
def outRow (h k : Nat) : Nat := k / h
def outCol (h k : Nat) : Nat := k % h
def sourceFlat (h w k : Nat) : Nat := outCol h k * w + outRow h k

-- Ravel is modeled as an arbitrary atom lookup, so the offset result does
-- not depend on a particular dtype or on distinct source values.
def gathered {α : Type} (h w : Nat) (source : Nat → α) : List α :=
  (sites h w).map fun k => source (sourceFlat h w k)

theorem swapped_shape (h w : Nat) : outShape h w = [w, h] := by
  simp [outShape, sourceShape]

theorem trailing_width (h w : Nat) : outWidth h w = h := by
  simp [outWidth, swapped_shape]

theorem output_size (h w : Nat) : shapeSize (outShape h w) = h * w := by
  simp [swapped_shape, shapeSize, Nat.mul_comm]

theorem shape_atom_count (h w : Nat) :
    shapeSize (outShape h w) = shapeSize (sourceShape h w) := by
  simp [swapped_shape, shapeSize, sourceShape, Nat.mul_comm]

theorem gathered_length {α : Type} (h w : Nat) (source : Nat → α) :
    (gathered h w source).length = shapeSize (outShape h w) := by
  simp [gathered, sites]

theorem zero_height {α : Type} (w : Nat) (source : Nat → α) :
    outShape 0 w = [w, 0] ∧ sites 0 w = [] ∧ gathered 0 w source = [] := by
  simp [swapped_shape, sites, shapeSize, gathered]

theorem zero_width {α : Type} (h : Nat) (source : Nat → α) :
    outShape h 0 = [0, h] ∧ sites h 0 = [] ∧ gathered h 0 source = [] := by
  simp [swapped_shape, sites, shapeSize, gathered]

theorem positive_extents (h w k : Nat) (valid : k < w * h) :
    0 < h ∧ 0 < w := by
  cases h <;> cases w <;> simp_all

-- Coordinates -> flat index; used both for output and source layouts.
theorem row_major_bound (rows cols r c : Nat) (hr : r < rows) (hc : c < cols) :
    r * cols + c < rows * cols := by
  calc
    r * cols + c < r * cols + cols := Nat.add_lt_add_left hc _
    _ = (r + 1) * cols := by simp [Nat.add_mul]
    _ ≤ rows * cols := Nat.mul_le_mul_right cols hr

theorem split_flat (h w k : Nat) (valid : k < w * h) :
    outRow h k < w ∧ outCol h k < h ∧
      outRow h k * h + outCol h k = k := by
  have hp := (positive_extents h w k valid).1
  refine ⟨(Nat.div_lt_iff_lt_mul hp).2 valid, Nat.mod_lt _ hp, ?_⟩
  simpa [outRow, outCol, Nat.mul_comm, Nat.add_comm] using Nat.mod_add_div k h

theorem split_coordinate (h r c : Nat) (hc : c < h) :
    outRow h (r * h + c) = r ∧ outCol h (r * h + c) = c := by
  have hp : 0 < h := Nat.lt_of_le_of_lt (Nat.zero_le c) hc
  constructor
  · simp [outRow, Nat.add_comm (r * h), Nat.add_mul_div_right, hp, Nat.div_eq_of_lt hc]
  · simp [outCol, Nat.add_comm (r * h), Nat.mod_eq_of_lt hc]

-- Output (r,c) maps to source (c,r), with the source bound proved independently.
theorem coordinate_transpose (h w r c : Nat) (hr : r < w) (hc : c < h) :
    r * h + c < w * h ∧
      sourceFlat h w (r * h + c) = c * w + r ∧ c * w + r < h * w := by
  have split := split_coordinate h r c hc
  exact ⟨row_major_bound w h r c hr hc,
    by simp [sourceFlat, split.1, split.2], row_major_bound h w c r hc hr⟩

theorem flat_transpose (h w k : Nat) (valid : k < w * h) :
    sourceFlat h w k = (k % h) * w + k / h ∧ sourceFlat h w k < h * w := by
  have split := split_flat h w k valid
  exact ⟨rfl, row_major_bound h w (outCol h k) (outRow h k) split.2.1 split.1⟩

-- This explicitly states the machine-correspondence premise instead of
-- assuming Float64 divide/tolerant floor implements natural division.
theorem runtime_offset_if_exact (h w k runtimeRow runtimeCol : Nat)
    (valid : k < w * h) (rowExact : runtimeRow = k / h)
    (colExact : runtimeCol = k % h) :
    runtimeCol * w + runtimeRow = sourceFlat h w k ∧
      runtimeCol * w + runtimeRow < h * w := by
  subst runtimeRow
  subst runtimeCol
  exact ⟨rfl, (flat_transpose h w k valid).2⟩

-- If the source atom count fits a nonnegative machine bound, so do
-- every source offset and the multiplication intermediate. This does not
-- prove byte-size/allocation feasibility or the Float64 premise above.
theorem representable_offsets (h w k limit : Nat) (valid : k < w * h)
    (fits : h * w ≤ limit) :
    outCol h k * w ≤ limit ∧ sourceFlat h w k < limit := by
  have bound := (flat_transpose h w k valid).2
  have intermediate : outCol h k * w ≤ sourceFlat h w k := Nat.le_add_right _ _
  exact ⟨Nat.le_trans intermediate (Nat.le_trans (Nat.le_of_lt bound) fits),
    Nat.lt_of_lt_of_le bound fits⟩

end TransposeTrial

#print axioms TransposeTrial.swapped_shape
#print axioms TransposeTrial.trailing_width
#print axioms TransposeTrial.output_size
#print axioms TransposeTrial.shape_atom_count
#print axioms TransposeTrial.gathered_length
#print axioms TransposeTrial.zero_height
#print axioms TransposeTrial.zero_width
#print axioms TransposeTrial.positive_extents
#print axioms TransposeTrial.row_major_bound
#print axioms TransposeTrial.split_flat
#print axioms TransposeTrial.split_coordinate
#print axioms TransposeTrial.coordinate_transpose
#print axioms TransposeTrial.flat_transpose
#print axioms TransposeTrial.runtime_offset_if_exact
#print axioms TransposeTrial.representable_offsets
