import Std

/-!
Universal binary64 bit model of the classification recipes in
`src/mojj/numpy_predicates.mojo` and `src/mojj/_recipes.mojo`.

Every `BitVec 64` is admitted, including signed zeros, subnormals, infinities,
and every quiet/signaling NaN payload. The model assumes Mojo's Float64 bitcast
preserves the binary64 encoding, UInt64 comparisons are unsigned, the Int64
sign test is two's-complement signed comparison, and the recipe Boolean words
have their ordinary pointwise meanings. It does not verify bitcast, parser,
recipe dispatch, shape/dtype handling, floating-point exception behavior, or
the Mojo compiler. The source-to-model correspondence is manually inspected.

Only bundled Std is used. Bit masks reduce to natural-number remainders and
quotients; `simp` and `omega` construct kernel-checked proofs. The axiom reports
below contain only standard logical axioms, with no compiled-check axioms.
There are no user axioms or proof holes.
-/
namespace FloatPredicates

abbrev Bits := BitVec 64

-- Native primitive tests, matching `_test`'s masks and signed sign test.
def magnitude (bits : Bits) : Bits := bits &&& 0x7fffffffffffffff
def isInf (bits : Bits) : Bool := magnitude bits == 0x7ff0000000000000
def isNaN (bits : Bits) : Bool := (0x7ff0000000000000 : Bits).ult (magnitude bits)
def signBit (bits : Bits) : Bool := bits.slt 0

-- The three point-free recipes, also used by the native implementation.
def finiteRecipe (bits : Bits) : Bool := !(isInf bits || isNaN bits)
def positiveInfinityRecipe (bits : Bits) : Bool := isInf bits && !signBit bits
def negativeInfinityRecipe (bits : Bits) : Bool := isInf bits && signBit bits

-- Independent binary64 specifications: exponent field and complete encodings.
def finiteBits (bits : Bits) : Bool :=
  (bits &&& 0x7ff0000000000000) != 0x7ff0000000000000
def positiveInfinityBits (bits : Bits) : Bool := bits == 0x7ff0000000000000
def negativeInfinityBits (bits : Bits) : Bool := bits == 0xfff0000000000000

-- Clearing the sign bit is reduction modulo 2^63.
theorem magnitude_nat (bits : Bits) :
    (magnitude bits).toNat = bits.toNat % 9223372036854775808 := by
  change bits.toNat &&& (2^63 - 1) = bits.toNat % 2^63
  exact Nat.and_two_pow_sub_one_eq_mod _ _

-- The exponent mask keeps exactly the eleven bits above the fraction.
theorem exponent_div (n : Nat) :
    (n &&& 0x7ff0000000000000) / 4503599627370496 =
      (n / 4503599627370496) % 2048 := by
  change (n &&& 0x7ff0000000000000) / 2^52 = _
  rw [Nat.and_div_two_pow]
  change (n / 4503599627370496) &&& (2^11 - 1) = _
  exact Nat.and_two_pow_sub_one_eq_mod _ _

theorem exponent_mod (n : Nat) :
    (n &&& 0x7ff0000000000000) % 4503599627370496 = 0 := by
  change (n &&& 0x7ff0000000000000) % 2^52 = _
  rw [Nat.and_mod_two_pow]
  change (n % 4503599627370496) &&& 0 = 0
  simp

theorem finite_recipe_correct (bits : Bits) : finiteRecipe bits = finiteBits bits := by
  have hd := exponent_div bits.toNat
  have hm := exponent_mod bits.toNat
  apply Bool.eq_iff_iff.mpr
  simp [finiteRecipe, isInf, isNaN, finiteBits, BitVec.ult_eq_decide,
    ← BitVec.toNat_inj, magnitude_nat, BitVec.toNat_and]
  omega

theorem positive_infinity_recipe_correct (bits : Bits) :
    positiveInfinityRecipe bits = positiveInfinityBits bits := by
  have hb := bits.isLt
  apply Bool.eq_iff_iff.mpr
  simp [positiveInfinityRecipe, isInf, signBit, positiveInfinityBits,
    BitVec.slt_zero_eq_msb, BitVec.msb_eq_decide, ← BitVec.toNat_inj, magnitude_nat]
  omega

theorem negative_infinity_recipe_correct (bits : Bits) :
    negativeInfinityRecipe bits = negativeInfinityBits bits := by
  have hb := bits.isLt
  apply Bool.eq_iff_iff.mpr
  simp [negativeInfinityRecipe, isInf, signBit, negativeInfinityBits,
    BitVec.slt_zero_eq_msb, BitVec.msb_eq_decide, ← BitVec.toNat_inj, magnitude_nat]
  omega

end FloatPredicates

#print axioms FloatPredicates.finite_recipe_correct
#print axioms FloatPredicates.positive_infinity_recipe_correct
#print axioms FloatPredicates.negative_infinity_recipe_correct
