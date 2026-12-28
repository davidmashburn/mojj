import CheckedAddition
import FloatPredicates
import Extrema

/-!
Binary64 atom models for the equal-shape constructive dyads in
`primitive-basis/constructive/arrays.sk`. The order uses the existing
ripple-backed signed comparator, reverses it for two negative operands,
and puts negative zero before positive zero. NaN selection and quieting
precede order, and copysign replaces only the sign bit.

The references are `Extrema.minimumBits` / `maximumBits`, which model the
native Float64 numeric ordering and explicit zero/NaN rules, and a sign-mask
specification for copysign. The field-list connection reuses
`FloatPredicates.Constructive`'s low-first length-64 encoding.

These proofs check pure models. They do not verify Scott-list encodings,
SK translation or fixed points, dtype/shape validation, array traversal,
native Float64 bitcasts/comparisons, libc copysign, exception flags, or the Mojo compiler.
Source-to-model correspondence is manually inspected. No claim is made
about broadcasting or other dtypes.
-/
namespace FloatOrder

abbrev Bits := BitVec 64
open Extrema (sign magnitude quiet)

-- Literal Boolean wiring of floatLessSigns/floatLessBit in arrays.sk.
def floatLessBit (a b : Bits) : Bool :=
  if sign a ^^ sign b then sign a
  else if sign a then CheckedAddition.lessBit b a else CheckedAddition.lessBit a b

def floatMinimumOrdered (a b : Bits) : Bits := if floatLessBit a b then a else b
def floatMaximumOrdered (a b : Bits) : Bits := if floatLessBit a b then b else a
def floatMinimum (a b : Bits) : Bits :=
  if Extrema.nan a then quiet a
  else if Extrema.nan b then quiet b
  else floatMinimumOrdered a b
def floatMaximum (a b : Bits) : Bits :=
  if Extrema.nan a then quiet a
  else if Extrema.nan b then quiet b
  else floatMaximumOrdered a b

-- Signed two's-complement integers and binary64 magnitudes share the same
-- low 63 bits. This connects the ripple theorem to the floating bit order.
theorem int_magnitude (a : Bits) :
    a.toInt = ((magnitude a).toNat : Int) -
      (if sign a then 9223372036854775808 else 0) := by
  have hm := FloatPredicates.magnitude_nat a
  have hb := a.isLt
  have hs := BitVec.msb_eq_decide a
  change (magnitude a).toNat = a.toNat % 9223372036854775808 at hm
  rw [BitVec.toInt_eq_msb_cond]
  cases h : a.msb <;> simp [sign, h] at hs ⊢ <;> omega

theorem signedLess_same_sign (a b : Bits) (h : sign a = sign b) :
    CheckedAddition.lessBit a b = decide ((magnitude a).toNat < (magnitude b).toNat) := by
  apply Bool.eq_iff_iff.mpr
  rw [CheckedAddition.lessBit_iff]
  simp only [decide_eq_true_eq]
  rw [int_magnitude, int_magnitude, h]
  omega

theorem floatLessBit_magnitude (a b : Bits) :
    floatLessBit a b =
      if sign a != sign b then sign a
      else if sign a then decide ((magnitude b).toNat < (magnitude a).toNat)
      else decide ((magnitude a).toNat < (magnitude b).toNat) := by
  by_cases h : sign a = sign b
  · simp [floatLessBit, h, signedLess_same_sign a b h,
      signedLess_same_sign b a h.symm]
  · cases ha : sign a <;> cases hb : sign b <;> simp_all [floatLessBit]

theorem same_bits (a b : Bits) (hs : sign a = sign b)
    (hm : (magnitude a).toNat = (magnitude b).toNat) : a = b := by
  apply BitVec.eq_of_toInt_eq
  simp [int_magnitude, hs, hm]

theorem minimum_ordered_correct (a b : Bits) :
    floatMinimumOrdered a b =
      if Extrema.less a b then a
      else if Extrema.less b a then b
      else if sign b then b else a := by
  have same := same_bits a b
  rw [floatMinimumOrdered, floatLessBit_magnitude]
  cases ha : sign a <;> cases hb : sign b <;>
    simp [Extrema.less, ha, hb, BitVec.lt_def, ← BitVec.toNat_inj] at same ⊢ <;> grind

theorem maximum_ordered_correct (a b : Bits) :
    floatMaximumOrdered a b =
      if Extrema.less b a then a
      else if Extrema.less a b then b
      else if sign b then a else b := by
  have same := same_bits a b
  rw [floatMaximumOrdered, floatLessBit_magnitude]
  cases ha : sign a <;> cases hb : sign b <;>
    simp [Extrema.less, ha, hb, BitVec.lt_def, ← BitVec.toNat_inj] at same ⊢ <;> grind

theorem minimum_correct (a b : Bits) : floatMinimum a b = Extrema.minimumBits a b := by
  simp only [floatMinimum, Extrema.minimumBits, minimum_ordered_correct]

theorem maximum_correct (a b : Bits) : floatMaximum a b = Extrema.maximumBits a b := by
  simp only [floatMaximum, Extrema.maximumBits, maximum_ordered_correct]

-- The current native maximum is sign-flipped minimum; the imported theorem
-- connects that implementation form to the independent maximum reference.
theorem maximum_native_form (a b : Bits) :
    floatMaximum a b = Extrema.flip (Extrema.minimumBits (Extrema.flip a) (Extrema.flip b)) := by
  rw [maximum_correct, Extrema.maximum_from_minimum]

namespace Constructive

open FloatPredicates.Constructive (decode floatWithSign)

-- Literal take/drop and field-list wiring from the SK definitions.
def floatQuietNan (atom : List Bool) : List Bool := atom.take 51 ++ (true :: atom.drop 52)
def floatCopysign (a b : List Bool) : List Bool :=
  floatWithSign (FloatPredicates.Constructive.sign b) a

theorem quiet_length (atom : List Bool) (h : atom.length = 64) :
    (floatQuietNan atom).length = 64 := by simp [floatQuietNan, h]

theorem quiet_mask_bit (i : Nat) :
    (0x0008000000000000 : Bits).getLsbD i = decide (i = 51) := by
  change (BitVec.ofNat 64 (2^51)).getLsbD i = _
  rw [BitVec.getLsbD_ofNat]
  change (decide (i < 64) && (2^51).testBit i) = _
  rw [Nat.testBit_two_pow]
  by_cases h : i = 51 <;> simp [h, eq_comm]

theorem quiet_correct (atom : List Bool) (h : atom.length = 64) :
    decode (floatQuietNan atom) = quiet (decode atom) := by
  apply BitVec.eq_of_getLsbD_eq_iff.mpr
  intro i hi
  simp only [quiet, BitVec.getLsbD_or, quiet_mask_bit, decode,
    BitVec.getLsbD_setWidth, hi, decide_true, Bool.true_and,
    BitVec.getLsbD_ofBoolListLE, List.getD_eq_getElem?_getD]
  by_cases low : i < 51
  · have ne : i ≠ 51 := by omega
    simp [floatQuietNan, List.getElem?_append, h, low, ne,
      List.getElem?_eq_getElem (show i < atom.length by omega)]
  · by_cases equal : i = 51
    · simp [floatQuietNan, h, equal]
    · have above : 52 ≤ i := by omega
      have offset : i - 51 = (i - 52) + 1 := by omega
      have index : 52 + (i - 52) = i := by omega
      simp [floatQuietNan, List.getElem?_append, h, low, equal, offset,
        List.getElem?_drop, index]

def copysignBits (a b : Bits) : Bits :=
  (a &&& 0x7fffffffffffffff) ||| (b &&& 0x8000000000000000)

theorem copysign_length (a b : List Bool) (ha : a.length = 64) :
    (floatCopysign a b).length = 64 := by
  exact FloatPredicates.Constructive.withSign_length _ a ha

theorem copysign_correct (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    decode (floatCopysign a b) = copysignBits (decode a) (decode b) := by
  apply BitVec.eq_of_toNat_eq
  rw [floatCopysign, FloatPredicates.Constructive.withSign_nat _ a ha,
    FloatPredicates.Constructive.signbit_correct b hb]
  simp only [copysignBits, BitVec.toNat_or]
  change _ = (FloatPredicates.magnitude (decode a)).toNat |||
    ((decode b) &&& FloatPredicates.signMask).toNat
  rw [FloatPredicates.sign_mask_nat]
  have bound : (FloatPredicates.magnitude (decode a)).toNat < 2^63 := by
    rw [FloatPredicates.magnitude_nat]
    exact Nat.mod_lt _ (by decide)
  simpa [FloatPredicates.magnitude, Nat.add_comm, Nat.or_comm] using
    Nat.two_pow_add_eq_or_of_lt bound (FloatPredicates.signBit (decode b)).toNat

-- The list model keeps the source's field extraction and branching. The
-- existing ripple circuit model supplies the raw signed comparisons.
def floatLessBit (a b : List Bool) : Bool :=
  let sa := FloatPredicates.Constructive.sign a
  let sb := FloatPredicates.Constructive.sign b
  if sa ^^ sb then sa
  else if sa then CheckedAddition.lessBit (decode b) (decode a)
  else CheckedAddition.lessBit (decode a) (decode b)
def floatMinimumOrdered (a b : List Bool) : List Bool := if floatLessBit a b then a else b
def floatMaximumOrdered (a b : List Bool) : List Bool := if floatLessBit a b then b else a
def floatSelect (operation : List Bool → List Bool → List Bool) (a b : List Bool) : List Bool :=
  if FloatPredicates.Constructive.floatIsnan a then floatQuietNan a
  else if FloatPredicates.Constructive.floatIsnan b then floatQuietNan b
  else operation a b
def floatMinimum := floatSelect floatMinimumOrdered
def floatMaximum := floatSelect floatMaximumOrdered

theorem less_correct (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    floatLessBit a b = FloatOrder.floatLessBit (decode a) (decode b) := by
  simp [floatLessBit, FloatOrder.floatLessBit,
    FloatPredicates.Constructive.signbit_correct a ha,
    FloatPredicates.Constructive.signbit_correct b hb,
    FloatPredicates.signBit, BitVec.slt_zero_eq_msb, Extrema.sign]
  rfl

theorem isnan_model (a : List Bool) (ha : a.length = 64) :
    FloatPredicates.Constructive.floatIsnan a = Extrema.nan (decode a) := by
  rw [FloatPredicates.Constructive.isnan_correct a ha]
  rfl

theorem minimum_correct (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    decode (floatMinimum a b) = Extrema.minimumBits (decode a) (decode b) := by
  rw [← FloatOrder.minimum_correct]
  cases na : Extrema.nan (decode a) <;> cases nb : Extrema.nan (decode b) <;>
    cases order : FloatOrder.floatLessBit (decode a) (decode b) <;>
    simp [floatMinimum, floatSelect, floatMinimumOrdered, isnan_model a ha,
      isnan_model b hb, quiet_correct a ha, quiet_correct b hb,
      less_correct a b ha hb, FloatOrder.floatMinimum, FloatOrder.floatMinimumOrdered,
      na, nb, order]

theorem maximum_correct (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    decode (floatMaximum a b) = Extrema.maximumBits (decode a) (decode b) := by
  rw [← FloatOrder.maximum_correct]
  cases na : Extrema.nan (decode a) <;> cases nb : Extrema.nan (decode b) <;>
    cases order : FloatOrder.floatLessBit (decode a) (decode b) <;>
    simp [floatMaximum, floatSelect, floatMaximumOrdered, isnan_model a ha,
      isnan_model b hb, quiet_correct a ha, quiet_correct b hb,
      less_correct a b ha hb, FloatOrder.floatMaximum, FloatOrder.floatMaximumOrdered,
      na, nb, order]

theorem extrema_lengths (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    (floatMinimum a b).length = 64 ∧ (floatMaximum a b).length = 64 := by
  cases na : FloatPredicates.Constructive.floatIsnan a <;>
    cases nb : FloatPredicates.Constructive.floatIsnan b <;> cases order : floatLessBit a b <;>
    simp [floatMinimum, floatMaximum, floatSelect, floatMinimumOrdered,
      floatMaximumOrdered, quiet_length a ha, quiet_length b hb, ha, hb, na, nb, order]

-- Every binary64 encoding has the required list representation, so this
-- quantifies over all 2^128 ordered pairs, rather than a finite fixture set.
theorem dyads_correct (a b : Bits) :
    decode (floatMinimum (FloatPredicates.Constructive.digits a)
      (FloatPredicates.Constructive.digits b)) = Extrema.minimumBits a b ∧
    decode (floatMaximum (FloatPredicates.Constructive.digits a)
      (FloatPredicates.Constructive.digits b)) = Extrema.maximumBits a b ∧
    decode (floatCopysign (FloatPredicates.Constructive.digits a)
      (FloatPredicates.Constructive.digits b)) = copysignBits a b := by
  have ha := FloatPredicates.Constructive.digits_length a
  have hb := FloatPredicates.Constructive.digits_length b
  simpa only [FloatPredicates.Constructive.decode_digits] using
    And.intro (minimum_correct _ _ ha hb)
      (And.intro (maximum_correct _ _ ha hb) (copysign_correct _ _ ha hb))

end Constructive

end FloatOrder

#print axioms FloatOrder.floatLessBit_magnitude
#print axioms FloatOrder.minimum_correct
#print axioms FloatOrder.maximum_correct
#print axioms FloatOrder.maximum_native_form
#print axioms FloatOrder.Constructive.quiet_correct
#print axioms FloatOrder.Constructive.quiet_length
#print axioms FloatOrder.Constructive.copysign_correct
#print axioms FloatOrder.Constructive.copysign_length
#print axioms FloatOrder.Constructive.extrema_lengths
#print axioms FloatOrder.Constructive.dyads_correct
