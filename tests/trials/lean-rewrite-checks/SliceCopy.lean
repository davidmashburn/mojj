import SliceRows
import SliceInterval

/-!
Connect the row loop and last-axis span of arrays.mojo:_sliced at each
output atom. Inputs have dense row-major storage. The total function
`source` represents that storage. `SliceRows.position_lt` bounds every successful
lookup by its actual length. The proof models the arithmetic, not the
Mojo compiler, allocator, or the memory transfer primitive.
-/
namespace SliceCopy
open SliceRows

variable {α : Type}

-- Slice one source row if the loop found one. A missing row is all fill.
def copied (source : Nat → α) (fill : α) (a : Axis) (axes : List Axis)
    (row col : Nat) : α :=
  match loop axes row a.input 0 with
  | none => fill
  | some base =>
    SliceInterval.slice (fun i => source (base + i.toNat)) fill
      a.input a.output a.offset col

def readAt (source : Nat → α) (fill : α) (axes : List Axis) (j : Nat) : α :=
  ((position axes j).map source).getD fill

theorem copied_eq (source : Nat → α) (fill : α) (a : Axis) (axes : List Axis)
    (j : Nat) (valid : j < ((a :: axes).map Axis.output).prod) :
    copied source fill a axes (j / a.output) (j % a.output) =
      readAt source fill (a :: axes) j := by
  have hc := (output_digits a axes j valid).1
  unfold copied readAt
  rw [loop_eq, position]
  cases hp : position axes (j / a.output) with
  | none => cases shift a (j % a.output) <;> rfl
  | some p =>
    simp only [Option.map_some, Nat.zero_add]
    rw [SliceInterval.slice_eq_coordinate _ _ _ _ _ _ (by omega)]
    simp only [shift]
    split <;> simp [Nat.add_comm]

theorem empty_source (source : Nat → α) (fill : α) (axes : List Axis)
    (empty : (axes.map Axis.input).prod = 0) (j : Nat) :
    readAt source fill axes j = fill := by
  unfold readAt
  cases h : position axes j with
  | none => rfl
  | some p =>
    have := position_lt axes h
    omega

-- The actual loop starts at the first covered column rather than zero.
-- Move that initial offset into the row-local span to use copied_eq.
open SliceInterval

def spanCopy (source : Nat → α) (fill : α) (a : Axis) (axes : List Axis)
    (row col : Nat) : α :=
  let n := count a.input a.output a.offset
  let start := left a.offset
  if n ≤ 0 then fill else
  match loop axes row a.input (start + a.offset).toNat with
  | none => fill
  | some origin =>
    copySpan (fun i => source i.toNat) (fun _ => fill) origin start n col

theorem split_origin (source : Nat → α) (fill : α) (a : Axis) (axes : List Axis)
    (row col : Nat) :
    spanCopy source fill a axes row col = copied source fill a axes row col := by
  simp only [spanCopy, copied, loop_eq]
  cases h : position axes row with
  | none => simp
  | some p =>
    simp only [Option.map_some, Nat.zero_add, slice]
    split
    · rfl
    · simp only [copySpan]
      split
      · have hstart : 0 ≤ left a.offset + a.offset := by unfold left; omega
        congr 1
        omega
      · rfl

theorem span_eq (source : Nat → α) (fill : α) (a : Axis) (axes : List Axis)
    (j : Nat) (valid : j < ((a :: axes).map Axis.output).prod) :
    spanCopy source fill a axes (j / a.output) (j % a.output) =
      readAt source fill (a :: axes) j := by
  rw [split_origin, copied_eq source fill a axes j valid]

-- The source span ends within the dense input, so it never crosses
-- from the final row into unallocated storage.
theorem span_fits (a : Axis) (axes : List Axis) (row origin : Nat)
    (hit : 0 < count a.input a.output a.offset)
    (found : loop axes row a.input (left a.offset + a.offset).toNat = some origin) :
    origin + (count a.input a.output a.offset).toNat ≤
      ((a :: axes).map Axis.input).prod := by
  rw [loop_eq] at found
  cases h : position axes row with
  | none => simp [h] at found
  | some p =>
    simp [h] at found
    have bound := Nat.mul_le_mul_left a.input (position_lt axes h)
    change a.input * (p + 1) ≤ _ at bound
    rw [Nat.mul_succ] at bound
    simp only [List.map_cons, List.prod_cons]
    have hstart : 0 ≤ left a.offset + a.offset := by unfold left; omega
    unfold count stop at *
    omega

end SliceCopy

#print axioms SliceCopy.copied_eq
#print axioms SliceCopy.empty_source
#print axioms SliceCopy.split_origin
#print axioms SliceCopy.span_eq
#print axioms SliceCopy.span_fits
