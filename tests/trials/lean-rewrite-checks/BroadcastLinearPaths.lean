import BroadcastProductPaths
import WrapLinear

/-!
Add/subtract reuse the existing independent broadcast pair enumerations.
Public shapes are slowest-axis-first. Dispatch covers scalar, equal-shape,
singleton, general and zero-extent paths. Compatible shapes and agreement of
readers inside each buffer are the boundary assumptions. Index arithmetic is
unbounded. The scalar arithmetic and typed dispatch boundary is WrapLinear's.
-/
namespace BroadcastLinearPaths

open Broadcast (offset compatible)
open BroadcastProductPaths (axes count actualPairs logicalPairs)
open WrapProduct (Bits signedRange Batch)
open WrapLinear (Op exact checkedPass nativeResult reference typedReference typedNative)

theorem typed_linear_row_major {α β : Type} (op : Op) (xs ys : List Nat)
    (ok : (axes xs ys).all compatible)
    (x x' : Nat → α) (y y' : Nat → β)
    (hx : ∀ i < xs.prod, x i = x' i) (hy : ∀ i < ys.prod, y i = y' i)
    (pack : List (α × β) → Batch) (floatOp : Bits → Bits → Bits) :
    typedReference op floatOp (pack (actualPairs xs ys x y)) =
      typedNative op floatOp (pack (logicalPairs xs ys x' y')) := by
  rw [BroadcastProductPaths.pairs_agree_in_bounds xs ys ok x x' y y' hx hy,
    WrapLinear.typed_reference_eq_native]

/-- Applies to integers and to either mixed dtype after its 0/1 embedding. -/
theorem checked_none_iff_position (op : Op) (xs ys : List Nat) (x y : Nat → Bits) :
    checkedPass op (actualPairs xs ys x y) = none ↔
      ∃ i < count xs ys,
        ¬ signedRange (exact op (x (offset Prod.fst (axes xs ys) i)).toInt
          (y (offset Prod.snd (axes xs ys) i)).toInt) := by
  rw [BroadcastProductPaths.actualPairs_eq_logicalPairs, WrapLinear.checkedPass_none_iff]
  simp only [logicalPairs, List.mem_map, List.mem_range]
  constructor
  · rintro ⟨p, ⟨i, hi, rfl⟩, h⟩
    exact ⟨i, hi, h⟩
  · rintro ⟨i, hi, h⟩
    exact ⟨_, ⟨i, hi, rfl⟩, h⟩

theorem overflow_retries_whole_output (op : Op) (xs ys : List Nat) (x y : Nat → Bits)
    (i : Nat) (hi : i < count xs ys)
    (overflow : ¬ signedRange (exact op (x (offset Prod.fst (axes xs ys) i)).toInt
      (y (offset Prod.snd (axes xs ys) i)).toInt)) :
    checkedPass op (actualPairs xs ys x y) = none ∧
      reference op (actualPairs xs ys x y) = nativeResult op (logicalPairs xs ys x y) := by
  constructor
  · exact (checked_none_iff_position op xs ys x y).mpr ⟨i, hi, overflow⟩
  · rw [WrapLinear.reference_eq_native, BroadcastProductPaths.actualPairs_eq_logicalPairs]

theorem empty_output (op : Op) (xs ys : List Nat) (x y : Nat → Bits)
    (empty : count xs ys = 0) :
    actualPairs xs ys x y = [] ∧
      checkedPass op (actualPairs xs ys x y) = some [] ∧
      reference op (actualPairs xs ys x y) = [] := by
  have hp : actualPairs xs ys x y = [] := by
    simp [BroadcastProductPaths.actualPairs_eq_logicalPairs, logicalPairs, empty]
  simp [hp, checkedPass, WrapProduct.collect, reference, nativeResult]

end BroadcastLinearPaths

#print axioms BroadcastLinearPaths.typed_linear_row_major
#print axioms BroadcastLinearPaths.checked_none_iff_position
#print axioms BroadcastLinearPaths.overflow_retries_whole_output
#print axioms BroadcastLinearPaths.empty_output
