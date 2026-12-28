import InsertionTable
import CopyCapacity

/-!
The comparison table for copy uses inclusive endpoints. Reuse the signed
column fold for insertion, with a different comparison. Model the *numeric
value* of a control. A one-row fold can return a Bool which gather itself
converts to 0 or 1. The proof makes no claim that the intermediate dtype
is always Int64.
-/
namespace CopyTable
open InsertionTable CopySites

def endpoint (xs : List Nat) (i : Nat) := (ends xs)[i]?.getD 0

def bitAt (xs : List Nat) (i j : Nat) := decide (endpoint xs i ≤ j)

def flat (xs : List Nat) (p : Nat) : Int64 :=
  word (bitAt xs (p / xs.sum) (p % xs.sum)).toNat

def controls (xs : List Nat) : List Int :=
  (List.range xs.sum).map fun j => (rightSum (flat xs) xs.sum j 0 xs.length).toInt

theorem ends_length (xs : List Nat) : (ends xs).length = xs.length := by
  induction xs <;> simp [ends, *]

theorem all_ends (xs : List Nat) :
    (List.range xs.length).map (endpoint xs) = ends xs := by
  apply List.ext_getElem (by simp [ends_length])
  intro i _ hi
  simp [endpoint, List.getElem?_eq_getElem hi]

theorem count_range (f : Nat → Bool) (start n : Nat) :
    Insertion.count f start n =
      ((List.range n).map fun i => (f (start + i)).toNat).sum := by
  induction n generalizing start with
  | zero => simp [Insertion.count]
  | succ n ih =>
    rw [Insertion.count, ih, List.range_succ_eq_map]
    simp [Function.comp_def, Nat.add_assoc, Nat.add_comm 1]

theorem column (xs : List Nat) (j : Nat) :
    Insertion.count (fun i => bitAt xs i j) 0 xs.length = itemAt xs j := by
  rw [count_range, itemAt_eq_sum_comparisons]
  conv => rhs; rw [← all_ends xs]
  simp [Function.comp_def, Bool.toNat, bitAt]

theorem cell (xs : List Nat) {i j : Nat} (hi : i < xs.length) (hj : j < xs.sum) :
    i * xs.sum + j < xs.length * xs.sum ∧ i < (ends xs).length ∧
    flat xs (i * xs.sum + j) = word (bitAt xs i j).toNat := by
  refine ⟨offset_lt hi hj, by rwa [ends_length], ?_⟩
  simp [flat, Nat.mul_comm i xs.sum, Nat.mul_add_div (show xs.sum > 0 by omega),
    Nat.div_eq_of_lt hj, Nat.mod_eq_of_lt hj]

theorem exact_controls (xs : List Nat) (fits : xs.length * xs.sum < limit) :
    controls xs = (itemIndices xs).map Int.ofNat := by
  simp only [controls, itemIndices, List.map_map]
  apply List.map_congr_left
  intro j hj
  have inside := List.mem_range.mp hj
  have bound : xs.length < limit := by
    have h := Nat.mul_le_mul_left xs.length (show 1 ≤ xs.sum by omega)
    rw [Nat.mul_one] at h
    omega
  rw [rightSum_exact (fun i => bitAt xs i j) _ _ _ _ _ bound
      (fun i _ hi => (cell xs (by omega : i < xs.length) inside).2.2), column]
  have small := Nat.lt_trans (itemAt_lt_length xs j inside) bound
  exact Int64.toInt_ofNat_of_lt small

/-- All output sites of the guarded table select exactly the repeated rows. -/
theorem copy {α : Type} (read : Nat → α) (items width : Nat) (count : Nat → Nat)
    (h : CopyCapacity.accepts ((2^63 - 1) / 8)
      (((List.range items).map count).map Int.ofNat)) :
    Gather.gather ((List.range (items * width)).map read) items width
      (controls ((List.range items).map count)) =
    some (CopyItems.loop read width items id count) := by
  have fits := ((CopyCapacity.accepts_iff _ _).mp h).2.2
  simp [Function.comp_def] at fits
  change items * ((List.range items).map count).sum ≤ (2^63 - 1) / 8 at fits
  rw [exact_controls _ (by simp only [List.length_map, List.length_range, limit]; omega)]
  exact gather_eq_copy read items width count

end CopyTable

#print axioms CopyTable.cell
#print axioms CopyTable.column
#print axioms CopyTable.exact_controls
#print axioms CopyTable.copy
