import ComplementAddition
import Extrema
import SignedMinimum

/-!
Ordinary dyadic maximum from minimum in src/mojj/real_verbs.mojo.
The selector takes the right operand whenever its strict comparison is false,
including ties and unordered binary64 comparisons. This is distinct from
Extrema.minimumBits and PairMinimum.minimumBits (the NumPy-style operations).

Int64 values are mathematical Ints restricted by ComplementAddition.Fits.
Order reversal is c(x) = -1 - x, evaluated as one checked subtraction. For binary64, reversal flips
only the sign bit, including on signaling NaNs, and ordered comparisons return
false if either operand is NaN. The Float64 duality theorem covers all
2^64 encodings and compares complete bits. Flags, traps, hardware/compiler
comparison or sign-flip behavior, Noun dispatch, promotion, arrays, and shape
validation are outside the model. Boolean order reversal is logical not.
-/
namespace StrictMaximum

-- Reusable selection abstraction: right operand on false, including ties.
def chooseMin {α : Type} (lt : α → α → Bool) (a b : α) : α :=
  if lt a b then a else b

def chooseMax {α : Type} (lt : α → α → Bool) (a b : α) : α :=
  if lt b a then a else b

theorem max_from_min {α : Type} (rev : α → α) (lt : α → α → Bool)
    (involutive : ∀ a, rev (rev a) = a)
    (reverses : ∀ a b, lt (rev a) (rev b) = lt b a) (a b : α) :
    chooseMax lt a b = rev (chooseMin lt (rev a) (rev b)) := by
  simp only [chooseMax, chooseMin, reverses]
  cases lt b a <;> simp [involutive]

namespace Integers
open ComplementAddition

def less (a b : Int) : Bool := decide (a < b)
def ordinaryMin := chooseMin less
def ordinaryMax := chooseMax less

theorem complement_involutive (a : Int) : complement (complement a) = a := by
  unfold complement
  omega

theorem complement_reverses (a b : Int) :
    less (complement a) (complement b) = less b a := by
  apply Bool.eq_iff_iff.mpr
  simp [less, complement]

theorem maximum_from_minimum (a b : Int) :
    ordinaryMax a b = complement (ordinaryMin (complement a) (complement b)) :=
  max_from_min complement less complement_involutive complement_reverses a b

theorem ordinaryMax_eq_max (a b : Int) : ordinaryMax a b = max a b := by
  by_cases hab : b < a <;> by_cases hba : a ≤ b <;>
    simp [ordinaryMax, chooseMax, less, Int.max_def, hab, hba] <;> omega

theorem selected_min_fits (a b : Int) (ha : Fits a) (hb : Fits b) :
    Fits (ordinaryMin a b) := by
  unfold ordinaryMin chooseMin
  split <;> assumption

theorem all_max_stages_safe (a b : Int) (ha : Fits a) (hb : Fits b) :
    Fits (complement a) ∧ Fits (complement b) ∧
    Fits (ordinaryMin (complement a) (complement b)) ∧
    Fits (complement (ordinaryMin (complement a) (complement b))) := by
  have ca := (complement_fits a).mpr ha
  have cb := (complement_fits b).mpr hb
  have hm := selected_min_fits _ _ ca cb
  exact ⟨ca, cb, hm, (complement_fits _).mpr hm⟩

def maximumByMinimum (a b : Int) : Option Int := do
  let left ← checkedComplement a
  let right ← checkedComplement b
  checkedComplement (ordinaryMin left right)

theorem checked_maximum (a b : Int) (ha : Fits a) (hb : Fits b) :
    maximumByMinimum a b = some (max a b) := by
  unfold maximumByMinimum
  rw [checkedComplement_total a ha, checkedComplement_total b hb]
  change checkedComplement (ordinaryMin (complement a) (complement b)) = some (max a b)
  rw [checkedComplement_total _ (all_max_stages_safe a b ha hb).2.2.1,
    ← maximum_from_minimum, ordinaryMax_eq_max]

theorem int64_boundaries :
    complement (-(2^63)) = 2^63 - 1 ∧
    complement (2^63 - 1) = -(2^63) ∧
    maximumByMinimum (-(2^63)) (2^63 - 1) = some (2^63 - 1) := by decide

-- A BitVec decoder supplies the Int64 hypotheses, without excluding MIN/MAX.
theorem checked_maximum_all_int64 (a b : BitVec 64) :
    maximumByMinimum a.toInt b.toInt = some (max a.toInt b.toInt) :=
  checked_maximum _ _ (bitvec_fits a) (bitvec_fits b)

end Integers

namespace Booleans

theorem maximum_from_minimum (a b : Bool) :
    (a || b) = !(!a && !b) := by cases a <;> cases b <;> rfl

end Booleans

namespace Binary64
open Extrema

-- Extrema.less is the numeric bit ordering; explicit guards give IEEE ordered <.
def orderedLess (a b : Bits) : Bool :=
  if nan a || nan b then false else less a b

def ordinaryMin := chooseMin orderedLess
def ordinaryMax := chooseMax orderedLess

theorem nan_flip (a : Bits) : nan (flip a) = nan a := by
  simp only [nan, magnitude_flip]

theorem ordered_reverse (a b : Bits) :
    orderedLess (flip a) (flip b) = orderedLess b a := by
  simp only [orderedLess, nan_flip, reverse_order, Bool.or_comm]

theorem maximum_from_minimum (a b : Bits) :
    ordinaryMax a b = flip (ordinaryMin (flip a) (flip b)) :=
  max_from_min flip orderedLess flip_twice ordered_reverse a b

-- The existing ordinary minimum abstraction agrees on all non-NaN pairs.
theorem reuse_ordinary_minimum (a b : Bits)
    (ha : nan a = false) (hb : nan b = false) :
    ordinaryMin a b = SignedMinimum.ordinaryMin a b := by
  simp only [ordinaryMin, chooseMin, orderedLess, ha, hb]
  rfl

-- Unordered pairs retain the exact right input, without quieting its NaN.
theorem unordered_right (a b : Bits) (h : nan a = true ∨ nan b = true) :
    ordinaryMin a b = b ∧ ordinaryMax a b = b := by
  rcases h with h | h <;>
    simp [ordinaryMin, ordinaryMax, chooseMin, chooseMax, orderedLess, h]

theorem signed_zero_examples :
    ordinaryMax 0x0000000000000000 0x8000000000000000 = 0x8000000000000000 ∧
    ordinaryMax 0x8000000000000000 0x0000000000000000 = 0x0000000000000000 ∧
    ordinaryMin 0x0000000000000000 0x8000000000000000 = 0x8000000000000000 ∧
    ordinaryMin 0x8000000000000000 0x0000000000000000 = 0x0000000000000000 := by decide

-- Distinct signs and signaling/quiet payloads make preservation visible.
theorem nan_payload_examples :
    ordinaryMax 0x7ff00000000000ab 0xfff00000000000cd = 0xfff00000000000cd ∧
    ordinaryMin 0xfff80000000000ab 0x7ff80000000000cd = 0x7ff80000000000cd ∧
    ordinaryMax 0x7ff00000000000ab 0x3ff0000000000000 = 0x3ff0000000000000 ∧
    ordinaryMin 0x3ff0000000000000 0xfff00000000000cd = 0xfff00000000000cd := by decide

-- The ordinary selector cannot be silently replaced by NumPy minimum/maximum.
theorem numpy_maximum_differs :
    ordinaryMax 0x0000000000000000 0x8000000000000000 ≠
      maximumBits 0x0000000000000000 0x8000000000000000 := by decide
end Binary64
end StrictMaximum

#print axioms StrictMaximum.max_from_min
#print axioms StrictMaximum.Integers.complement_involutive
#print axioms StrictMaximum.Integers.complement_reverses
#print axioms StrictMaximum.Integers.maximum_from_minimum
#print axioms StrictMaximum.Integers.ordinaryMax_eq_max
#print axioms StrictMaximum.Integers.selected_min_fits
#print axioms StrictMaximum.Integers.all_max_stages_safe
#print axioms StrictMaximum.Integers.checked_maximum
#print axioms StrictMaximum.Integers.int64_boundaries
#print axioms StrictMaximum.Integers.checked_maximum_all_int64
#print axioms StrictMaximum.Booleans.maximum_from_minimum
#print axioms StrictMaximum.Binary64.nan_flip
#print axioms StrictMaximum.Binary64.ordered_reverse
#print axioms StrictMaximum.Binary64.maximum_from_minimum
#print axioms StrictMaximum.Binary64.reuse_ordinary_minimum
#print axioms StrictMaximum.Binary64.unordered_right
#print axioms StrictMaximum.Binary64.signed_zero_examples
#print axioms StrictMaximum.Binary64.nan_payload_examples
#print axioms StrictMaximum.Binary64.numpy_maximum_differs
