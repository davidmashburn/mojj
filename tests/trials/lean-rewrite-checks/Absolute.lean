import NegateCopysign

/-!
NumPy absolute value from ordinary magnitude and wrapping addition.

For integer y, shift negative values one step toward zero. Ordinary
magnitude now has an Int64 result. Add the step back with wrapping
arithmetic, including at the most negative integer. The proof works
for any implementation of the unreachable floating addition.

For Bool the step is false and addition is OR. For Float64 copy the
sign of positive one onto y. The model checks the bits of every encoding.
The list theorem assumes elementwise evaluation on matching shapes.
Runtime coercions, broadcasting and floating-point status need separate checks.
-/
namespace Absolute
open TypedNegation

def intMinAbsoluteFloat : Bits := 0x43e0000000000000

-- Int64: the reference uses native wrapping absolute, including Int64.MIN.
def intNativeAbs (y : Bits) : Bits := y.abs
def intNegativeMask (y : Bits) : Bits :=
  if intSignbitBody y then 1#64 else 0#64
def intNumpyAdd (x y : Bits) : Bits := x + y

theorem int_negative_mask (y : Bits) :
    intNegativeMask y = if y.msb then 1#64 else 0#64 := by
  simp only [intNegativeMask, int_signbit_body, intSignbitReference]

def intShifted (y : Bits) : Bits := intNumpyAdd y (intNegativeMask y)

-- This is the crucial dtype obligation: ordinary abs cannot promote here.
theorem int_shifted_ne_min (y : Bits) : intShifted y ≠ BitVec.intMin 64 := by
  simp only [intShifted, intNumpyAdd, int_negative_mask]
  cases hs : y.msb with
  | false =>
    simp only [Bool.false_eq_true, ite_false, BitVec.add_zero]
    exact BitVec.ne_intMin_of_msb_eq_false (by decide) hs
  | true =>
    simp only [ite_true]
    have hy := BitVec.msb_eq_true_iff_two_mul_ge.mp hs
    have bound := y.isLt
    intro heq
    have hn := congrArg BitVec.toNat heq
    change (y.toNat + 1) % 18446744073709551616 = 9223372036854775808 at hn
    omega

-- A distinct output constructor makes the promotion observable in the model.
inductive IntAbsResult where
  | int64 (bits : Bits)
  | float64 (bits : Bits)
  deriving DecidableEq

def ordinaryIntAbs (y : Bits) : IntAbsResult :=
  if y = BitVec.intMin 64 then .float64 intMinAbsoluteFloat
  else .int64 (BitVec.ofNat 64 y.toInt.natAbs)

-- The float branch accepts a callback rather than assuming any float-add law.
-- The theorem below universally quantifies over the callback and never uses it.
def numpyAddMask (floatAdd : Bits → Bits → Bits)
    (value : IntAbsResult) (mask : Bits) : IntAbsResult :=
  match value with
  | .int64 y => .int64 (intNumpyAdd y mask)
  | .float64 y => .float64 (floatAdd y mask)

def intCandidate (floatAdd : Bits → Bits → Bits) (y : Bits) : IntAbsResult :=
  numpyAddMask floatAdd (ordinaryIntAbs (intShifted y)) (intNegativeMask y)

theorem ordinary_abs_min_promotes :
    ordinaryIntAbs (BitVec.intMin 64) = .float64 intMinAbsoluteFloat := by
  simp [ordinaryIntAbs]

theorem ordinary_abs_nonmin (y : Bits) (h : y ≠ BitVec.intMin 64) :
    ordinaryIntAbs y = .int64 (intNativeAbs y) := by
  simp only [ordinaryIntAbs, h, ↓reduceIte]
  congr 1
  have ha := BitVec.toInt_abs_eq_natAbs_of_ne_intMin h
  have he := congrArg (BitVec.ofInt 64) ha
  simpa only [BitVec.ofInt_toInt, BitVec.ofInt_natCast, intNativeAbs] using he.symm

theorem int_shifted_abs_stays_int (y : Bits) :
    ordinaryIntAbs (intShifted y) = .int64 (intNativeAbs (intShifted y)) :=
  ordinary_abs_nonmin _ (int_shifted_ne_min y)

theorem int_wrapping_identity (y : Bits) :
    intNumpyAdd (intNativeAbs (intShifted y)) (intNegativeMask y) = intNativeAbs y := by
  simp only [intNumpyAdd, intNativeAbs, intShifted, int_negative_mask]
  cases hs : y.msb with
  | false => simp [hs, BitVec.abs_eq]
  | true =>
    simp only [ite_true]
    apply BitVec.eq_of_toNat_eq
    have hy := BitVec.msb_eq_true_iff_two_mul_ge.mp hs
    have bound := y.isLt
    have ht : (y + 1#64).toNat = (y.toNat + 1) % 18446744073709551616 := rfl
    cases hz : (y + 1#64).msb with
    | false =>
      have hh := BitVec.msb_eq_false_iff_two_mul_lt.mp hz
      simp only [BitVec.toNat_add, BitVec.toNat_abs, hs, hz, ite_true,
        Bool.false_eq_true, ite_false, BitVec.toNat_ofNat]
      omega
    | true =>
      have hh := BitVec.msb_eq_true_iff_two_mul_ge.mp hz
      simp only [BitVec.toNat_add, BitVec.toNat_abs, hs, hz, ite_true,
        BitVec.toNat_ofNat]
      omega

theorem int_candidate (floatAdd : Bits → Bits → Bits) (y : Bits) :
    intCandidate floatAdd y = .int64 (intNativeAbs y) := by
  rw [intCandidate, int_shifted_abs_stays_int]
  simp only [numpyAddMask, int_wrapping_identity]

theorem int_min_candidate (floatAdd : Bits → Bits → Bits) :
    intCandidate floatAdd (BitVec.intMin 64) = .int64 (BitVec.intMin 64) := by
  rw [int_candidate]
  simp [intNativeAbs]

-- Bool: comparison is numeric 0/1, NumPy addition is logical OR.
def boolNumpyAdd (x y : Bool) : Bool := x || y
def ordinaryBoolAbs (y : Bool) : Bool := y
def boolNativeAbs (y : Bool) : Bool := y

def boolCandidate (y : Bool) : Bool :=
  let n := boolSignbitBody y
  boolNumpyAdd (ordinaryBoolAbs (boolNumpyAdd y n)) n

theorem bool_candidate (y : Bool) : boolCandidate y = boolNativeAbs y := by
  simp [boolCandidate, bool_signbit_body, boolSignbitReference, boolNumpyAdd, ordinaryBoolAbs, boolNativeAbs]

-- Float64: the native reference independently decodes exponent and fraction.
def floatNativeAbs (y : Bits) : Bits := BitVec.ofNat 64 (magnitudeRank y)
def floatCandidate (y : Bits) : Bits := NegateCopysign.copySign y positiveOne

private theorem magnitude_nat (y : Bits) :
    (y &&& magnitudeMask).toNat = y.toNat % 9223372036854775808 := by
  change y.toNat &&& (2^63 - 1) = y.toNat % 2^63
  exact Nat.and_two_pow_sub_one_eq_mod _ _

theorem float_candidate_eq_clear_sign (y : Bits) :
    floatCandidate y = y &&& magnitudeMask := by
  have h : positiveOne &&& signMask = 0#64 := by decide
  simp only [floatCandidate, NegateCopysign.copySign, h, BitVec.or_zero]

theorem float_candidate (y : Bits) : floatCandidate y = floatNativeAbs y := by
  apply BitVec.eq_of_toNat_eq
  rw [float_candidate_eq_clear_sign, magnitude_nat]
  simp only [floatNativeAbs, BitVec.toNat_ofNat, magnitudeRank_eq_mod]
  have bound := y.isLt
  omega

theorem float_clears_sign (y : Bits) : (floatCandidate y).msb = false := by
  rw [float_candidate_eq_clear_sign, BitVec.msb_and]
  have h : magnitudeMask.msb = false := by decide
  simp only [h, Bool.and_false]

theorem float_preserves_fields (y : Bits) :
    exponent (floatCandidate y) = exponent y ∧
    fraction (floatCandidate y) = fraction y := by
  have hm : (floatCandidate y).toNat = y.toNat % 9223372036854775808 := by
    rw [float_candidate_eq_clear_sign, magnitude_nat]
  have bound := y.isLt
  simp only [exponent, fraction, hm]
  omega

theorem float_preserves_nan (y : Bits) :
    ieeeNaN (floatCandidate y) = ieeeNaN y := by
  obtain ⟨he, hf⟩ := float_preserves_fields y
  simp only [ieeeNaN, he, hf]

theorem float_signed_zeros :
    floatCandidate positiveZero = positiveZero ∧
    floatCandidate negativeZero = positiveZero := by decide

-- Binary64 exponent 1086 = bias 1023 + 63, with zero fraction and sign.
theorem int_min_promotion_encoding :
    decodedSign intMinAbsoluteFloat = false ∧
    exponent intMinAbsoluteFloat = 1086 ∧ fraction intMinAbsoluteFloat = 0 := by decide

-- Each scalar lane preserves its dtype; scalar equality lifts elementwise.
inductive Scalar where
  | int64 (bits : Bits)
  | bool (value : Bool)
  | float64 (bits : Bits)
  deriving DecidableEq

def liftIntAbs : IntAbsResult → Scalar
  | .int64 y => .int64 y
  | .float64 y => .float64 y

def numpyAbsoluteReference : Scalar → Scalar
  | .int64 y => .int64 (intNativeAbs y)
  | .bool y => .bool (boolNativeAbs y)
  | .float64 y => .float64 (floatNativeAbs y)

def numpyAbsoluteCandidate (floatAdd : Bits → Bits → Bits) : Scalar → Scalar
  | .int64 y => liftIntAbs (intCandidate floatAdd y)
  | .bool y => .bool (boolCandidate y)
  | .float64 y => .float64 (floatCandidate y)

theorem numpy_absolute_candidate (floatAdd : Bits → Bits → Bits) (y : Scalar) :
    numpyAbsoluteCandidate floatAdd y = numpyAbsoluteReference y := by
  cases y with
  | int64 y => simp only [numpyAbsoluteCandidate, int_candidate, liftIntAbs,
      numpyAbsoluteReference]
  | bool y => simp only [numpyAbsoluteCandidate, bool_candidate, numpyAbsoluteReference]
  | float64 y => simp only [numpyAbsoluteCandidate, float_candidate, numpyAbsoluteReference]

theorem numpy_absolute_list (floatAdd : Bits → Bits → Bits) (ys : List Scalar) :
    ys.map (numpyAbsoluteCandidate floatAdd) = ys.map numpyAbsoluteReference := by
  induction ys with
  | nil => rfl
  | cons y ys ih => simp only [List.map_cons, numpy_absolute_candidate, ih]

theorem boundary_examples :
    intShifted (BitVec.intMin 64) = 0x8000000000000001 ∧
    intNativeAbs (intShifted (BitVec.intMin 64)) = 0x7fffffffffffffff ∧
    intNumpyAdd 0x7fffffffffffffff 1 = BitVec.intMin 64 ∧
    boolCandidate false = false ∧ boolCandidate true = true ∧
    floatCandidate 0xfff0000000000000 = 0x7ff0000000000000 ∧
    floatCandidate 0xfff0000000000001 = 0x7ff0000000000001 ∧
    floatCandidate 0xfff80000000000ab = 0x7ff80000000000ab := by decide

end Absolute

#print axioms Absolute.int_negative_mask
#print axioms Absolute.int_shifted_ne_min
#print axioms Absolute.ordinary_abs_min_promotes
#print axioms Absolute.ordinary_abs_nonmin
#print axioms Absolute.int_shifted_abs_stays_int
#print axioms Absolute.int_wrapping_identity
#print axioms Absolute.int_candidate
#print axioms Absolute.int_min_candidate
#print axioms Absolute.bool_candidate
#print axioms Absolute.float_candidate_eq_clear_sign
#print axioms Absolute.float_candidate
#print axioms Absolute.float_clears_sign
#print axioms Absolute.float_preserves_fields
#print axioms Absolute.float_preserves_nan
#print axioms Absolute.float_signed_zeros
#print axioms Absolute.int_min_promotion_encoding
#print axioms Absolute.numpy_absolute_candidate
#print axioms Absolute.numpy_absolute_list
#print axioms Absolute.boundary_examples
