import DropTake

/-!
A model of the leading axes of arrays.mojo:_sliced. The axes are
listed from fastest varying to slowest varying. A shift outside the
input signals fill. Shapes are already validated and representable.
-/

namespace SliceRows

structure Axis where
  input : Nat
  output : Nat
  offset : Int

def takeAxis (width : Nat) (count : Int) : Axis :=
  ⟨width, count.natAbs, if count < 0 then (width : Int) - count.natAbs else 0⟩

def shift (a : Axis) (j : Nat) : Option Nat :=
  let k := (j : Int) + a.offset
  if 0 ≤ k ∧ k < a.input then some k.toNat else none

theorem shift_lt {a : Axis} {j i : Nat} (h : shift a j = some i) : i < a.input := by
  simp only [shift] at h
  split at h <;> simp_all <;> omega

theorem drop_axis (width : Nat) (count : Int) (fits : (width : Int) ≤ DropTake.limit) :
    takeAxis width (DropTake.phrase count width) =
      takeAxis width (DropTake.retained count width) :=
  congrArg (takeAxis width) (DropTake.phrase_eq_retained count width (by omega) fits)

-- Dropping never introduces fill, even though taking may do so.
theorem drop_inside (width : Nat) (count : Int) (j : Nat)
    (valid : j < (takeAxis width (DropTake.retained count width)).output) :
    shift (takeAxis width (DropTake.retained count width)) j =
      some (j + count.toNat) := by
  simp only [shift, takeAxis, DropTake.retained] at valid ⊢
  split at valid <;> simp_all only [↓reduceIte]
  all_goals repeat' first | split | (first | rfl | omega | (congr 1; omega))

-- Direct specification: translate each digit, then flatten against the
-- input extents. Failure at any axis means the entire row needs fill.
def position : List Axis → Nat → Option Nat
  | [], _ => some 0
  | a :: axes, row => do
      let k ← shift a (row % a.output)
      let q ← position axes (row / a.output)
      pure (k + a.input * q)

-- Native loop instead accumulates a source origin and a running stride.
def loop : List Axis → Nat → Nat → Nat → Option Nat
  | [], _, _, origin => some origin
  | a :: axes, row, stride, origin => do
      let k ← shift a (row % a.output)
      loop axes (row / a.output) (stride * a.input) (origin + stride * k)

theorem loop_eq (axes : List Axis) (row stride origin : Nat) :
    loop axes row stride origin =
      (position axes row).map (fun p => origin + stride * p) := by
  induction axes generalizing row stride origin with
  | nil => simp [loop, position]
  | cons a axes ih =>
    cases h : shift a (row % a.output) with
    | none => simp [loop, position, h]
    | some k =>
      cases hp : position axes (row / a.output) <;>
        simp [loop, position, h, ih, hp, Nat.mul_add, Nat.mul_assoc, Nat.add_assoc]

theorem position_lt (axes : List Axis) {row p : Nat} (h : position axes row = some p) :
    p < (axes.map Axis.input).prod := by
  induction axes generalizing row p with
  | nil => simp [position] at h; simp [← h]
  | cons a axes ih =>
    cases hk : shift a (row % a.output) with
    | none => simp [position, hk] at h
    | some k =>
      cases hp : position axes (row / a.output) with
      | none => simp [position, hk, hp] at h
      | some q =>
        simp [position, hk, hp] at h
        have bound := Nat.mul_le_mul_left a.input (ih hp)
        change a.input * (q + 1) ≤ _ at bound
        rw [Nat.mul_succ] at bound
        have := shift_lt hk
        simp only [List.map_cons, List.prod_cons]
        omega

theorem output_digits (a : Axis) (axes : List Axis) (row : Nat)
    (valid : row < ((a :: axes).map Axis.output).prod) :
    row % a.output < a.output ∧ row / a.output < (axes.map Axis.output).prod := by
  simp only [List.map_cons, List.prod_cons] at valid
  have pos : 0 < a.output := by
    by_cases hz : a.output = 0
    · simp [hz] at valid
    · omega
  exact ⟨Nat.mod_lt _ pos, (Nat.div_lt_iff_lt_mul pos).mpr (by rwa [Nat.mul_comm])⟩

end SliceRows

#print axioms SliceRows.shift_lt
#print axioms SliceRows.drop_axis
#print axioms SliceRows.drop_inside
#print axioms SliceRows.loop_eq
#print axioms SliceRows.position_lt
#print axioms SliceRows.output_digits
