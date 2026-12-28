import Gather

/-!
Copy after count validation and scalar extension. A run for item i has
count i copies of the source block starting at (position i) * width.
The gather construction repeats positions. The direct loop emits atoms
one at a time. Shapes, counts and output storage must be representable.
-/
namespace CopyItems

open Gather
variable {α : Type}

def positions (items : Nat) (position count : Nat → Nat) : List Nat :=
  (List.range items).flatMap fun i => List.replicate (count i) (position i)

def loop (read : Nat → α) (width items : Nat) (position count : Nat → Nat) : List α :=
  (List.range items).flatMap fun i =>
    (List.range (count i)).flatMap fun _ =>
      (List.range width).map fun k => read (position i * width + k)

theorem valid_positions {items extent : Nat} {position : Nat → Nat}
    (valid : ∀ i < items, position i < extent) (count : Nat → Nat) :
    ∀ j ∈ positions items position count, j < extent := by
  intro j hj
  obtain ⟨i, hi, h⟩ := List.mem_flatMap.mp hj
  rw [(List.mem_replicate.mp h).2]
  exact valid i (List.mem_range.mp hi)

theorem normalize_positions {extent : Nat} (js : List Nat)
    (valid : ∀ j ∈ js, j < extent) :
    (js.map Int.ofNat).mapM (NormalizeIndex.normalize extent) = some js := by
  induction js with
  | nil => simp
  | cons j js ih =>
    rw [List.forall_mem_cons] at valid
    have ok : NormalizeIndex.normalize extent (Int.ofNat j) = some j := by
      change NormalizeIndex.normalize extent (j : Int) = some j
      rw [← NormalizeIndex.numpyRaise_eq_normalize]
      unfold NormalizeIndex.numpyRaise
      split
      · omega
      · rw [ite_eq_right (by omega)]
        rfl
    rw [List.map_cons, List.mapM_cons, ok, ih valid.2]
    rfl

theorem read_block (read : Nat → α) (width : Nat) {extent j : Nat} (hj : j < extent) :
    block ((List.range (extent * width)).map read) width j =
      (List.range width).map (fun k => read (j * width + k)) := by
  apply List.ext_getElem?
  intro k
  rw [block, List.getElem?_take, List.getElem?_drop, List.getElem?_map, List.getElem?_map]
  by_cases hk : k < width
  · have bound := Nat.mul_le_mul_right width hj
    rw [Nat.succ_mul] at bound
    rw [ite_eq_left hk, List.getElem?_range (by omega), List.getElem?_range hk]
    rfl
  · rw [ite_eq_right hk, List.getElem?_eq_none (by simp; omega)]
    rfl

theorem emit_copies (n : Nat) (row : List α) :
    (List.replicate n row).flatten = (List.range n).flatMap (fun _ => row) := by
  induction n with
  | zero => simp
  | succ n ih =>
    rw [List.replicate_succ, List.flatten_cons, ih, List.range_succ_eq_map]
    simp [List.flatMap_map]

theorem positions_length (items : Nat) (position count : Nat → Nat) :
    (positions items position count).length = ((List.range items).map count).sum := by
  simp [positions, List.length_flatMap]

theorem selected_eq (read : Nat → α) (extent width items : Nat) (position count : Nat → Nat)
    (valid : ∀ i < items, position i < extent) :
    (positions items position count).flatMap (block ((List.range (extent * width)).map read) width) =
      loop read width items position count := by
  rw [positions, List.flatMap_assoc, loop, List.flatMap_def, List.flatMap_def]
  congr 1
  apply List.map_congr_left
  intro i hi
  rw [List.flatMap_replicate, read_block read width (valid i (List.mem_range.mp hi)), emit_copies]

theorem copy_eq (read : Nat → α) (extent width items : Nat) (position count : Nat → Nat)
    (valid : ∀ i < items, position i < extent) :
    gather ((List.range (extent * width)).map read) extent width
      ((positions items position count).map Int.ofNat) =
    some (loop read width items position count) := by
  rw [gather, normalize_positions _ (valid_positions valid count), Option.map_some,
    selected_eq read extent width items position count valid]

theorem loop_length (read : Nat → α) (extent width items : Nat) (position count : Nat → Nat)
    (valid : ∀ i < items, position i < extent) :
    (loop read width items position count).length =
      ((List.range items).map count).sum * width := by
  have h := result_length (by simp) _ (copy_eq read extent width items position count valid)
  rwa [List.length_map, positions_length] at h

end CopyItems

#print axioms CopyItems.valid_positions
#print axioms CopyItems.normalize_positions
#print axioms CopyItems.read_block
#print axioms CopyItems.emit_copies
#print axioms CopyItems.copy_eq
#print axioms CopyItems.positions_length
#print axioms CopyItems.selected_eq
#print axioms CopyItems.loop_length
