import RowMajor
import SliceChoices
import SliceCopy

/-!
Connect the lists built by signed take in arrays.sk to the row loop.
Each axis supplies a list of optional source digits. Extend each previous
offset with every next digit. A missing digit propagates fill. The axes
here are stored fastest first, so recursion builds outer prefixes first.
-/
namespace SliceOffsets

open SliceRows SliceChoices SliceCopy

structure Request where
  width : Nat
  count : Int

def axis (r : Request) := takeAxis r.width r.count

def extend (width : Nat) (prior digit : Option Nat) : Option Nat := do
  let j ← digit
  let i ← prior
  pure (width * i + j)

def offsets : List Request → List (Option Nat)
  | [] => [some 0]
  | r :: rs =>
    (offsets rs).flatMap fun prior =>
      (choices r.width r.count).map (extend r.width prior)

theorem choices_range (r : Request) :
    choices r.width r.count =
      (List.range (axis r).output).map (shift (axis r)) := by
  apply List.ext_getElem?
  intro j
  by_cases h : j < r.count.natAbs
  · rw [choices_at _ _ _ h, List.getElem?_map, List.getElem?_range (show j < (axis r).output from h)]
    rfl
  · rw [List.getElem?_eq_none (by rw [choices_length]; omega),
        List.getElem?_eq_none (by simpa [axis, takeAxis] using Nat.le_of_not_gt h)]

theorem step (a : Axis) (axes : List Axis) (i j : Nat) (h : j < a.output) :
    extend a.input (position axes i) (shift a j) =
      position (a :: axes) (a.output * i + j) := by
  have pos : 0 < a.output := by omega
  rw [position, Nat.mul_add_mod, Nat.mul_add_div pos, Nat.mod_eq_of_lt h,
      Nat.div_eq_of_lt h, Nat.add_zero]
  simp only [extend, Nat.add_comm]

theorem offsets_eq (rs : List Request) :
    offsets rs = (List.range ((rs.map axis).map Axis.output).prod).map
      (position (rs.map axis)) := by
  induction rs with
  | nil => rfl
  | cons r rs ih =>
    rw [offsets, ih, List.flatMap_map, List.map_cons, List.map_cons, List.prod_cons,
        RowMajor.chunks, List.map_flatMap]
    apply congrArg (fun f => (List.range ((rs.map axis).map Axis.output).prod).flatMap f)
    funext i
    simp only [choices_range, List.map_map, Function.comp_def]
    apply List.map_congr_left
    intro j hj
    exact step (axis r) (rs.map axis) i j (List.mem_range.mp hj)

variable {α : Type}

def select (source : Nat → α) (fill : α) (rs : List Request) :=
  (offsets rs).map (fun j => (j.map source).getD fill)

theorem select_length (source : Nat → α) (fill : α) (rs : List Request) :
    (select source fill rs).length = ((rs.map axis).map Axis.output).prod := by
  simp [select, offsets_eq]

theorem select_eq_span (source : Nat → α) (fill : α) (r : Request) (rs : List Request)
    (j : Nat) (valid : j < (((r :: rs).map axis).map Axis.output).prod) :
    (select source fill (r :: rs))[j]? = some
      (spanCopy source fill (axis r) (rs.map axis)
        (j / (axis r).output) (j % (axis r).output)) := by
  rw [span_eq _ _ _ _ _ valid, select, offsets_eq, List.getElem?_map,
      List.getElem?_map, List.getElem?_range valid]
  rfl

end SliceOffsets

#print axioms SliceOffsets.choices_range
#print axioms SliceOffsets.step
#print axioms SliceOffsets.offsets_eq
#print axioms SliceOffsets.select_length
#print axioms SliceOffsets.select_eq_span
