import FloatStep
import Insertion

/-! Left insertion in sorted binary64 vectors. Every NaN comes after every
number. Signed zeros tie. Payloads, NaN signs and quiet bits do not affect
the insertion index. These statements model raw bits, not exception flags. -/

namespace FloatInsertion

open FloatStep (Bits mag)
open Extrema (nan sign)
open Insertion (Ascending StrictWeakOrder search count)

-- The construction first handles NaNs and zeros. Only the remaining
-- pairs go to the sign-aware order built from the ripple comparator.
def before (x y : Bits) : Bool :=
  if nan x then false else if nan y then true
  else if mag x = 0 ∧ mag y = 0 then false else FloatOrder.floatLessBit x y

-- For non-NaNs, Extrema.less is numeric less-than with the two zeros tied.
def reference (x y : Bits) : Bool :=
  (!nan x && !nan y && Extrema.less x y) || (!nan x && nan y)

theorem before_reference (x y : Bits) : before x y = reference x y := by
  rw [before, reference, FloatOrder.floatLessBit_magnitude, FloatStep.less_fields]
  cases nan x <;> cases nan y <;> simp <;> rfl

-- The bit lists take the same branches as the word-level comparator.
open FloatPredicates.Constructive (decode floatIsnan floatLogicalNot logicalNot_correct)
open FloatOrder.Constructive (isnan_model less_correct)

def listBefore (x y : List Bool) : Bool :=
  if floatIsnan x then false else if floatIsnan y then true
  else if floatLogicalNot x && floatLogicalNot y then false
  else FloatOrder.Constructive.floatLessBit x y

theorem zero_bits (x : List Bool) (hx : x.length = 64) :
    floatLogicalNot x = decide (mag (decode x) = 0) := by
  rw [logicalNot_correct x hx]
  have zero : mag (decode x) = 0 ↔ FloatPredicates.magnitude (decode x) = (0 : Bits) := by
    rw [← BitVec.toNat_inj]
    rfl
  apply Bool.eq_iff_iff.mpr
  simp [FloatPredicates.logicalNot, zero]

theorem list_before (x y : List Bool) (hx : x.length = 64) (hy : y.length = 64) :
    listBefore x y = before (decode x) (decode y) := by
  rw [listBefore, isnan_model x hx, isnan_model y hy, zero_bits x hx, zero_bits y hy,
    less_correct x y hx hy]
  simp [before]

-- Collapse the ties to a common integer. The sentinel is strictly larger
-- than the greatest possible magnitude, even before excluding NaNs.
def key (x : Bits) : Int :=
  if nan x then 9223372036854775808
  else if sign x then -(mag x : Int) else mag x

theorem before_iff (x y : Bits) : before x y ↔ key x < key y := by
  have mx := FloatStep.mag_bound x
  have my := FloatStep.mag_bound y
  rw [before_reference, reference, FloatStep.less_fields]
  cases hx : nan x <;> cases hy : nan y <;> cases sx : sign x <;> cases sy : sign y <;>
    simp [key, hx, hy, sx, sy] <;> omega

theorem strict_order : StrictWeakOrder before := by
  constructor
  · intro a b
    simp only [before_iff]
    omega
  · intro a b c
    simp only [before_iff]
    omega

theorem search_eq_count (rows : Nat → Bits) (n : Nat) (sorted : Ascending before rows n)
    (probe : Bits) :
    search (fun i => reference (rows i) probe) n =
      count (fun i => before (rows i) probe) 0 n := by
  simp only [← before_reference]
  exact Insertion.search_eq_count_of_ascending before strict_order rows n sorted probe

#print axioms before_reference
#print axioms list_before
#print axioms before_iff
#print axioms strict_order
#print axioms search_eq_count
end FloatInsertion
