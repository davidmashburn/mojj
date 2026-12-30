import Std.Tactic

/-!
Typed scalar reference bodies for negation and NumPy signbit.

Every 64-bit encoding is admitted. Int64 operations below are modular BitVec
operations, so the multiplication/subtraction law includes Int64.MIN. Float64
negation is compared bit-for-bit: the recipe XORs the sign mask, while an
independent IEEE reference decodes and rebuilds sign/exponent/fraction fields.
Both zeros, infinities, and every quiet/signaling NaN payload are included.
The signbit recipe compares a bitwise copysign(1.0, x) with zero; its ordered
comparison reference uses independently decoded fields and a signed rank.

This is a pure encoding model adapted from ComparisonBodies and Selection,
not a proof of Mojo/LLVM/hardware refinement or of any native floating
operation. It does not establish exception flags, signaling-NaN quieting,
bitcast fidelity, noun coercion, dtype/shape dispatch, or evaluation order.
The list lifts assume an elementwise map and a common shape. Only bundled Std
is used, with no custom axioms, native_decide, proof holes, or external oracle.
-/
namespace TypedNegation

abbrev Bits := BitVec 64

def signMask : Bits := 0x8000000000000000
def magnitudeMask : Bits := 0x7fffffffffffffff
def positiveZero : Bits := 0x0000000000000000
def negativeZero : Bits := 0x8000000000000000
def positiveOne : Bits := 0x3ff0000000000000
def negativeOne : Bits := 0xbff0000000000000

-- Independent modular arithmetic formulations, without a non-overflow premise.
def intNegBody (x : Bits) : Bits := x * (-1 : Bits)
def intNegReference (x : Bits) : Bits := 0 - x

theorem int_neg_body (x : Bits) : intNegBody x = intNegReference x := by
  change x * -(1#64) = 0#64 - x
  rw [BitVec.mul_neg, BitVec.mul_one, BitVec.zero_sub]

theorem int_min_negation :
    intNegBody (BitVec.intMin 64) = BitVec.intMin 64 ∧
    intNegReference (BitVec.intMin 64) = BitVec.intMin 64 := by
  constructor
  · rw [int_neg_body]
    change 0#64 - BitVec.intMin 64 = BitVec.intMin 64
    rw [BitVec.zero_sub, BitVec.neg_intMin]
  · change 0#64 - BitVec.intMin 64 = BitVec.intMin 64
    rw [BitVec.zero_sub, BitVec.neg_intMin]

-- Same independent arithmetic field decoding as the existing Selection model.
def decodedSign (x : Bits) : Bool := decide (9223372036854775808 ≤ x.toNat)
def exponent (x : Bits) : Nat := x.toNat / 4503599627370496 % 2048
def fraction (x : Bits) : Nat := x.toNat % 4503599627370496
def magnitudeRank (x : Bits) : Nat := 4503599627370496 * exponent x + fraction x
def ieeeNaN (x : Bits) : Bool := decide (exponent x = 2047 ∧ fraction x ≠ 0)

def floatNegBody (x : Bits) : Bits := x ^^^ signMask
def floatNegReference (x : Bits) : Bits :=
  BitVec.ofNat 64 ((if decodedSign x then 0 else 9223372036854775808) +
    4503599627370496 * exponent x + fraction x)

theorem decodedSign_eq_msb (x : Bits) : decodedSign x = x.msb := by
  simp [decodedSign, BitVec.msb_eq_decide]

theorem magnitudeRank_eq_mod (x : Bits) :
    magnitudeRank x = x.toNat % 9223372036854775808 := by
  have bound := x.isLt
  simp only [magnitudeRank, exponent, fraction]
  omega

private theorem magnitude_nat (x : Bits) :
    (x &&& magnitudeMask).toNat = x.toNat % 9223372036854775808 := by
  change x.toNat &&& (2^63 - 1) = x.toNat % 2^63
  exact Nat.and_two_pow_sub_one_eq_mod _ _

theorem float_neg_preserves_magnitude (x : Bits) :
    floatNegBody x &&& magnitudeMask = x &&& magnitudeMask := by
  apply BitVec.eq_of_toNat_eq
  change (x.toNat ^^^ 2^63) &&& (2^63 - 1) = x.toNat &&& (2^63 - 1)
  simp only [Nat.and_two_pow_sub_one_eq_mod, Nat.xor_mod_two_pow,
    Nat.mod_self, Nat.xor_zero]

theorem float_neg_flips_sign (x : Bits) :
    decodedSign (floatNegBody x) = !decodedSign x := by
  simp only [decodedSign_eq_msb, floatNegBody, BitVec.msb_xor]
  have hm : signMask.msb = true := by decide
  rw [hm]
  cases x.msb <;> rfl

theorem float_neg_body (x : Bits) : floatNegBody x = floatNegReference x := by
  have hm := congrArg BitVec.toNat (float_neg_preserves_magnitude x)
  rw [magnitude_nat, magnitude_nat] at hm
  have hr := magnitudeRank_eq_mod x
  simp only [magnitudeRank] at hr
  have hs := float_neg_flips_sign x
  have bound := (floatNegBody x).isLt
  apply BitVec.eq_of_toNat_eq
  cases hx : decodedSign x
  · rw [hx] at hs
    have hy : 9223372036854775808 ≤ (floatNegBody x).toNat := of_decide_eq_true hs
    simp only [floatNegReference, hx, Bool.false_eq_true, ite_false, BitVec.toNat_ofNat]
    omega
  · rw [hx] at hs
    have hy : ¬9223372036854775808 ≤ (floatNegBody x).toNat := by
      simpa only [Bool.not_true, decodedSign, decide_eq_false_iff_not] using hs
    simp only [floatNegReference, hx, ite_true, BitVec.toNat_ofNat]
    omega

theorem float_neg_preserves_fields (x : Bits) :
    exponent (floatNegBody x) = exponent x ∧
    fraction (floatNegBody x) = fraction x := by
  have hm := congrArg BitVec.toNat (float_neg_preserves_magnitude x)
  rw [magnitude_nat, magnitude_nat] at hm
  simp only [exponent, fraction]
  omega

theorem float_neg_preserves_nan (x : Bits) :
    ieeeNaN (floatNegBody x) = ieeeNaN x := by
  obtain ⟨he, hf⟩ := float_neg_preserves_fields x
  simp only [ieeeNaN, he, hf]

theorem float_neg_signed_zeros :
    floatNegBody positiveZero = negativeZero ∧
    floatNegBody negativeZero = positiveZero := by decide

theorem float_neg_involutive (x : Bits) : floatNegBody (floatNegBody x) = x := by
  simp [floatNegBody, BitVec.xor_assoc]

-- NumPy signbit: signed integers compare with zero; Bool embeds as 0 or 1.
def intSignbitReference (x : Bits) : Bool := x.msb
def intSignbitBody (x : Bits) : Bool := decide (x.toInt < 0)
def boolSignbitReference (_ : Bool) : Bool := false
def boolSignbitBody (x : Bool) : Bool := decide ((if x then (1 : Int) else 0) < 0)

theorem int_signbit_body (x : Bits) : intSignbitBody x = intSignbitReference x := by
  simpa only [intSignbitBody, intSignbitReference, BitVec.slt, BitVec.toInt_zero]
    using (BitVec.slt_zero_eq_msb (x := x))

theorem bool_signbit_body (x : Bool) : boolSignbitBody x = boolSignbitReference x := by
  cases x <;> decide

-- Copysign replaces every magnitude bit, including any NaN payload, with 1.0.
def copySignOne (x : Bits) : Bits :=
  (positiveOne &&& magnitudeMask) ||| (x &&& signMask)
def orderKey (x : Bits) : Int :=
  if decodedSign x then -(Int.ofNat (magnitudeRank x)) else Int.ofNat (magnitudeRank x)
def orderedLessZero (x : Bits) : Bool := !ieeeNaN x && decide (orderKey x < 0)
def floatSignbitReference (x : Bits) : Bool := x.getLsbD 63
def floatSignbitBody (x : Bits) : Bool := orderedLessZero (copySignOne x)

theorem copySignOne_decoded (x : Bits) :
    copySignOne x = if decodedSign x then negativeOne else positiveOne := by
  have hm : copySignOne x &&& magnitudeMask = positiveOne := by
    have hp : positiveOne &&& magnitudeMask = positiveOne := by decide
    have hz : signMask &&& magnitudeMask = 0#64 := by decide
    simp only [copySignOne, BitVec.and_or_distrib_right, BitVec.and_assoc,
      hp, hz, BitVec.and_zero, BitVec.or_zero]
  have hr := congrArg BitVec.toNat hm
  rw [magnitude_nat] at hr
  change (copySignOne x).toNat % 9223372036854775808 = 4607182418800017408 at hr
  have hs : decodedSign (copySignOne x) = decodedSign x := by
    simp only [decodedSign_eq_msb, copySignOne, BitVec.msb_or, BitVec.msb_and]
    have hp : positiveOne.msb = false := by decide
    have hm : magnitudeMask.msb = false := by decide
    have hz : signMask.msb = true := by decide
    simp only [hp, hm, hz, Bool.false_and, Bool.false_or, Bool.and_true]
  have bound := (copySignOne x).isLt
  apply BitVec.eq_of_toNat_eq
  cases hx : decodedSign x
  · rw [hx] at hs
    have hy : ¬9223372036854775808 ≤ (copySignOne x).toNat := by
      simpa only [decodedSign, decide_eq_false_iff_not] using hs
    simp only [Bool.false_eq_true, ite_false]
    change (copySignOne x).toNat = 4607182418800017408
    omega
  · rw [hx] at hs
    have hy : 9223372036854775808 ≤ (copySignOne x).toNat := of_decide_eq_true hs
    simp only [ite_true]
    change (copySignOne x).toNat = 13830554455654793216
    omega

theorem float_signbit_body (x : Bits) : floatSignbitBody x = floatSignbitReference x := by
  have hs : floatSignbitReference x = decodedSign x := by
    rw [decodedSign_eq_msb, BitVec.msb_eq_getLsbD_last]
    rfl
  rw [floatSignbitBody, copySignOne_decoded, hs]
  cases decodedSign x <;> decide

-- Concrete checks supplement the universal bit-exact statements.
theorem boundary_examples :
    intNegBody 0x8000000000000000 = 0x8000000000000000 ∧
    floatNegBody 0x7ff0000000000001 = 0xfff0000000000001 ∧
    floatNegBody 0xfff80000000000ab = 0x7ff80000000000ab ∧
    floatSignbitBody negativeZero = true ∧
    orderedLessZero negativeZero = false ∧
    floatSignbitBody 0xfff0000000000001 = true ∧
    floatSignbitBody 0x7ff0000000000001 = false := by decide

private theorem map_eq_of_pointwise {α β : Type} (f g : α → β)
    (h : ∀ x, f x = g x) (xs : List α) : xs.map f = xs.map g := by
  induction xs with
  | nil => rfl
  | cons x xs ih => simp only [List.map_cons, h x, ih]

theorem int_neg_list (xs : List Bits) :
    xs.map intNegBody = xs.map intNegReference :=
  map_eq_of_pointwise _ _ int_neg_body xs

theorem float_neg_list (xs : List Bits) :
    xs.map floatNegBody = xs.map floatNegReference :=
  map_eq_of_pointwise _ _ float_neg_body xs

theorem int_signbit_list (xs : List Bits) :
    xs.map intSignbitBody = xs.map intSignbitReference :=
  map_eq_of_pointwise _ _ int_signbit_body xs

theorem bool_signbit_list (xs : List Bool) :
    xs.map boolSignbitBody = xs.map boolSignbitReference :=
  map_eq_of_pointwise _ _ bool_signbit_body xs

theorem float_signbit_list (xs : List Bits) :
    xs.map floatSignbitBody = xs.map floatSignbitReference :=
  map_eq_of_pointwise _ _ float_signbit_body xs

end TypedNegation

#print axioms TypedNegation.int_neg_body
#print axioms TypedNegation.int_min_negation
#print axioms TypedNegation.float_neg_body
#print axioms TypedNegation.float_neg_preserves_magnitude
#print axioms TypedNegation.float_neg_flips_sign
#print axioms TypedNegation.float_neg_preserves_fields
#print axioms TypedNegation.float_neg_preserves_nan
#print axioms TypedNegation.float_neg_signed_zeros
#print axioms TypedNegation.float_neg_involutive
#print axioms TypedNegation.int_signbit_body
#print axioms TypedNegation.bool_signbit_body
#print axioms TypedNegation.copySignOne_decoded
#print axioms TypedNegation.float_signbit_body
#print axioms TypedNegation.boundary_examples
#print axioms TypedNegation.int_neg_list
#print axioms TypedNegation.float_neg_list
#print axioms TypedNegation.int_signbit_list
#print axioms TypedNegation.bool_signbit_list
#print axioms TypedNegation.float_signbit_list
