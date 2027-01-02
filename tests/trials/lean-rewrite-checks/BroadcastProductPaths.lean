import BroadcastPaths
import WrapProduct

/-!
A bridge between the existing broadcast visit model and product model.
Public shapes use ordinary (slowest-axis-first) order. The actual side uses
BroadcastPaths.dispatch, including its scalar, equal-shape, singleton and
empty shortcuts. The logical side enumerates all flat output positions.
The two readers for an array need only agree inside its storage. The model
assumes successful shape validation and unbounded index arithmetic.
-/
namespace BroadcastProductPaths

open Broadcast (align extent offset compatible)
open WrapProduct (Bits checkedPass nativeProduct referenceProduct signedRange
  Batch typedReference typedNative)

/-- Internal axes peel the fastest dimension first. -/
def axes (xs ys : List Nat) := align xs.reverse ys.reverse

def count (xs ys : List Nat) := ((axes xs ys).map extent).prod

/-- Values read by the actual dispatch plan, in its visit order. -/
def actualPairs {α β : Type} (xs ys : List Nat) (x : Nat → α) (y : Nat → β) : List (α × β) :=
  (BroadcastPaths.dispatch xs.reverse ys.reverse).map (fun p => (x p.1, y p.2))

/-- Independent flat output enumeration with the logical broadcast offsets. -/
def logicalPairs {α β : Type} (xs ys : List Nat) (x : Nat → α) (y : Nat → β) : List (α × β) :=
  (List.range (count xs ys)).map (fun i =>
    (x (offset Prod.fst (axes xs ys) i), y (offset Prod.snd (axes xs ys) i)))

/-- Includes every shortcut, even when the output has a zero extent. -/
theorem actualPairs_eq_logicalPairs {α β : Type} (xs ys : List Nat)
    (x : Nat → α) (y : Nat → β) : actualPairs xs ys x y = logicalPairs xs ys x y := by
  simp only [actualPairs, logicalPairs, count, axes, BroadcastPaths.dispatch_eq_visits,
    BroadcastTrace.visits_eq_offsets, List.map_map, Function.comp_def]

/-- Actual reads are in bounds, so padding outside either buffer is irrelevant. -/
theorem pairs_agree_in_bounds {α β : Type} (xs ys : List Nat)
    (ok : (axes xs ys).all compatible)
    (x x' : Nat → α) (y y' : Nat → β)
    (hx : ∀ i < xs.prod, x i = x' i) (hy : ∀ i < ys.prod, y i = y' i) :
    actualPairs xs ys x y = logicalPairs xs ys x' y' := by
  rw [← actualPairs_eq_logicalPairs]
  apply List.map_congr_left
  intro p hp
  obtain ⟨left, right⟩ := BroadcastPaths.dispatch_in_bounds xs ys ok p hp
  exact Prod.ext (hx _ left) (hy _ right)

/-- Instantiate pack with integers, maskIntegers, integerMasks, masks or floats.
    Both floating paths use the same scalar operation. -/
theorem typed_product_row_major {α β : Type} (xs ys : List Nat)
    (ok : (axes xs ys).all compatible)
    (x x' : Nat → α) (y y' : Nat → β)
    (hx : ∀ i < xs.prod, x i = x' i) (hy : ∀ i < ys.prod, y i = y' i)
    (pack : List (α × β) → Batch) (floatTimes : Bits → Bits → Bits) :
    typedReference floatTimes (pack (actualPairs xs ys x y)) =
      some (typedNative floatTimes (pack (logicalPairs xs ys x' y'))) := by
  rw [pairs_agree_in_bounds xs ys ok x x' y y' hx hy, WrapProduct.typed_reference_eq_native]

/-- Checked failure is exactly an overflow at some logical output position. -/
theorem integer_checked_none_iff_position (xs ys : List Nat) (x y : Nat → Bits) :
    checkedPass (actualPairs xs ys x y) = none ↔
      ∃ i < count xs ys,
        ¬ signedRange ((x (offset Prod.fst (axes xs ys) i)).toInt *
          (y (offset Prod.snd (axes xs ys) i)).toInt) := by
  rw [actualPairs_eq_logicalPairs, WrapProduct.checkedPass_none_iff]
  simp only [logicalPairs, List.mem_map, List.mem_range]
  constructor
  · rintro ⟨p, ⟨i, hi, rfl⟩, h⟩
    exact ⟨i, hi, h⟩
  · rintro ⟨i, hi, h⟩
    exact ⟨_, ⟨i, hi, rfl⟩, h⟩

/-- An overflow anywhere causes failure and still yields all logical outputs. -/
theorem integer_overflow_retries_whole_output (xs ys : List Nat) (x y : Nat → Bits)
    (i : Nat) (hi : i < count xs ys)
    (overflow : ¬ signedRange ((x (offset Prod.fst (axes xs ys) i)).toInt *
      (y (offset Prod.snd (axes xs ys) i)).toInt)) :
    checkedPass (actualPairs xs ys x y) = none ∧
      referenceProduct (actualPairs xs ys x y) = nativeProduct (logicalPairs xs ys x y) := by
  constructor
  · exact (integer_checked_none_iff_position xs ys x y).mpr ⟨i, hi, overflow⟩
  · rw [WrapProduct.referenceProduct_eq_native, actualPairs_eq_logicalPairs]

/-- Zero extents make the shortcut perform no reads and the checked pass succeeds. -/
theorem empty_output (xs ys : List Nat) (x y : Nat → Bits) (empty : count xs ys = 0) :
    actualPairs xs ys x y = [] ∧
      checkedPass (actualPairs xs ys x y) = some [] ∧
      referenceProduct (actualPairs xs ys x y) = [] := by
  have hp : actualPairs xs ys x y = [] := by
    simp [actualPairs_eq_logicalPairs, logicalPairs, empty]
  simp [hp, checkedPass, WrapProduct.collect, referenceProduct]

/-- Small witnesses exercise both scalar shortcuts, equal shape, the singleton
    branch, general broadcast, and compatible empty outputs. -/
example (x y : Nat → Bits) : actualPairs [] [2, 3] x y =
    (List.range 6).map (fun i => (x 0, y i)) := by rfl

example (x y : Nat → Bits) : actualPairs [2, 3] [] x y =
    (List.range 6).map (fun i => (x i, y 0)) := by rfl

example (x y : Nat → Bits) : actualPairs [2, 3] [2, 3] x y =
    (List.range 6).map (fun i => (x i, y i)) := by rfl

example (x y : Nat → Bits) : actualPairs [1] [1, 1] x y = [(x 0, y 0)] := by rfl

example : count [2, 1] [1, 3] = 6 ∧ (axes [2, 1] [1, 3]).all compatible := by decide

example (x y : Nat → Bits) : actualPairs [2, 1] [1, 3] x y =
    [(x 0, y 0), (x 0, y 1), (x 0, y 2),
     (x 1, y 0), (x 1, y 1), (x 1, y 2)] := by rfl

example (x y : Nat → Bits) : actualPairs [0, 3] [1, 3] x y = [] ∧
    (axes [0, 3] [1, 3]).all compatible := by
  constructor <;> rfl

end BroadcastProductPaths

#print axioms BroadcastProductPaths.actualPairs_eq_logicalPairs
#print axioms BroadcastProductPaths.pairs_agree_in_bounds
#print axioms BroadcastProductPaths.typed_product_row_major
#print axioms BroadcastProductPaths.integer_checked_none_iff_position
#print axioms BroadcastProductPaths.integer_overflow_retries_whole_output
#print axioms BroadcastProductPaths.empty_output
