import Std

/-!
Universal binary64 bit model of the classification recipes in
`src/mojj/numpy_predicates.mojo`, `src/mojj/_recipes.mojo`, and the seven
bit-list classifiers and four binary64 transforms in
`primitive-basis/constructive/arrays.sk`. The transform specifications model
`numpy_unary.mojo` and `core.mojo`. They assume abs clears the sign bit,
negation flips it, and ordered comparisons with NaNs are false.

Every `BitVec 64` is admitted, including signed zeros, subnormals, infinities,
and every quiet/signaling NaN payload. The model assumes Mojo's Float64 bitcast
preserves the binary64 encoding, UInt64 comparisons are unsigned, the Int64
sign test is two's-complement signed comparison, and the recipe Boolean words
have their ordinary pointwise meanings. It does not verify bitcast, parser,
recipe dispatch, shape/dtype handling, floating-point exception behavior, or
the Mojo compiler. The source-to-model correspondence is manually inspected.

Only bundled Std is used. List induction connects take/drop and Boolean
folds to positional values; bit masks reduce to natural-number remainders
and quotients. `simp` and `omega` construct kernel-checked proofs. The axiom reports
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

-- `numpy_truth.mojo` tests the same sign-cleared payload for nonzero.
def logicalNot (bits : Bits) : Bool := !(magnitude bits != 0)

-- Native bit specifications for the transform outputs. Sign preserves the
-- complete encoding of zeros and NaNs, and otherwise returns signed one.
def signMask : Bits := 0x8000000000000000
def signBits (bits : Bits) : Bits :=
  if isNaN bits || magnitude bits == 0 then bits
  else (bits &&& signMask) ||| 0x3ff0000000000000

theorem signBit_nat (bits : Bits) :
    (signBit bits).toNat = bits.toNat / 9223372036854775808 := by
  have bound := bits.isLt
  by_cases h : 9223372036854775808 ≤ bits.toNat <;>
    simp [signBit, BitVec.slt_zero_eq_msb, BitVec.msb_eq_decide, h] <;> omega

theorem sign_mask_nat (bits : Bits) :
    (bits &&& signMask).toNat = 9223372036854775808 * (signBit bits).toNat := by
  have bound := bits.isLt
  have low : (bits.toNat &&& 0x8000000000000000) % 9223372036854775808 = 0 := by
    change (bits.toNat &&& 0x8000000000000000) % 2^63 = 0
    rw [Nat.and_mod_two_pow]
    simp
  have high : (bits.toNat &&& 0x8000000000000000) / 9223372036854775808 =
      bits.toNat / 9223372036854775808 % 2 := by
    change (bits.toNat &&& 0x8000000000000000) / 2^63 = _
    rw [Nat.and_div_two_pow]
    simp
  change bits.toNat &&& 0x8000000000000000 =
    9223372036854775808 * (signBit bits).toNat
  rw [signBit_nat]
  omega

theorem negative_nat (bits : Bits) :
    (bits ^^^ signMask).toNat =
      (magnitude bits).toNat + 9223372036854775808 * (!signBit bits).toNat := by
  have bound := bits.isLt
  have low : (bits.toNat ^^^ 0x8000000000000000) % 9223372036854775808 =
      bits.toNat % 9223372036854775808 := by
    change (bits.toNat ^^^ 0x8000000000000000) % 2^63 = _
    rw [Nat.xor_mod_two_pow]
    simp
  have high : (bits.toNat ^^^ 0x8000000000000000) / 9223372036854775808 =
      (bits.toNat / 9223372036854775808) ^^^ 1 := by
    change (bits.toNat ^^^ 0x8000000000000000) / 2^63 = _
    rw [Nat.xor_div_two_pow]
  have sign_eq := signBit_nat bits
  simp only [BitVec.toNat_xor, signMask, magnitude_nat]
  cases h : signBit bits <;> simp [h] at sign_eq ⊢ <;>
    rw [← sign_eq] at high <;> simp at high <;> omega

namespace Constructive

-- Literal List Bool counterparts of the seven SK atom classifiers. SK's
-- `sign` returns the last digit, or false on an empty list.
def fraction (atom : List Bool) : List Bool := atom.take 52
def exponent (atom : List Bool) : List Bool := (atom.drop 52).take 11
def fractionNonzero (atom : List Bool) : Bool := (fraction atom).foldr Bool.or false
def exponentFull (atom : List Bool) : Bool := (exponent atom).foldr Bool.and true
def sign (atom : List Bool) : Bool := atom.getLastD false
def floatIsinf (atom : List Bool) : Bool := exponentFull atom && !fractionNonzero atom
def floatIsnan (atom : List Bool) : Bool := exponentFull atom && fractionNonzero atom
def floatIsfinite (atom : List Bool) : Bool := !exponentFull atom
def floatIsposinf (atom : List Bool) : Bool := floatIsinf atom && !sign atom
def floatIsneginf (atom : List Bool) : Bool := floatIsinf atom && sign atom
def floatLogicalNot (atom : List Bool) : Bool :=
  !(fractionNonzero atom || (exponent atom).foldr Bool.or false)

-- The positional value and the word consumed by the native predicates.
def value : List Bool → Nat
  | [] => 0
  | b :: bs => b.toNat + 2 * value bs

def decode (atom : List Bool) : Bits := (BitVec.ofBoolListLE atom).setWidth 64

theorem ofBoolListLE_value (atom : List Bool) :
    (BitVec.ofBoolListLE atom).toNat = value atom := by
  induction atom with
  | nil => rfl
  | cons b bs ih =>
    simp [BitVec.ofBoolListLE, BitVec.toNat_concat, value, ih, Nat.mul_comm,
      Nat.add_comm]

theorem value_lt (atom : List Bool) : value atom < 2 ^ atom.length := by
  simpa only [ofBoolListLE_value] using (BitVec.ofBoolListLE atom).isLt

theorem decode_value (atom : List Bool) (length_eq : atom.length = 64) :
    (decode atom).toNat = value atom := by
  simp only [decode, BitVec.toNat_setWidth, ofBoolListLE_value]
  exact Nat.mod_eq_of_lt (by simpa only [length_eq] using value_lt atom)

theorem value_append (xs ys : List Bool) :
    value (xs ++ ys) = value xs + 2 ^ xs.length * value ys := by
  induction xs with
  | nil => simp [value]
  | cons b bs ih =>
    simp [value, ih, Nat.pow_succ, Nat.mul_add,
      Nat.mul_assoc, Nat.mul_comm, Nat.add_assoc]

theorem value_take_drop (atom : List Bool) (n : Nat) (h : n ≤ atom.length) :
    value atom = value (atom.take n) + 2 ^ n * value (atom.drop n) := by
  calc
    value atom = value (atom.take n ++ atom.drop n) := by rw [List.take_append_drop]
    _ = _ := by rw [value_append]; simp [List.length_take, Nat.min_eq_left h]

theorem fold_or_value (atom : List Bool) :
    atom.foldr Bool.or false = decide (value atom ≠ 0) := by
  induction atom with
  | nil => rfl
  | cons b bs ih =>
    cases b <;> simp [value, ih] <;> omega

theorem fold_and_value (atom : List Bool) :
    atom.foldr Bool.and true = decide (value atom + 1 = 2 ^ atom.length) := by
  apply Bool.eq_iff_iff.mpr
  simp only [decide_eq_true_eq]
  induction atom with
  | nil => simp [value]
  | cons b bs ih =>
    cases b <;> simp [value, ih, Nat.pow_succ] <;> omega

-- A length-64 list has exactly a 52-bit fraction, an 11-bit exponent,
-- and a final sign digit. This connects the actual take/drop operations to
-- the positional representation; it is not an assumption about the fields.
theorem fields (atom : List Bool) (length_eq : atom.length = 64) :
    value atom = value (fraction atom) + 4503599627370496 * value (exponent atom) +
      9223372036854775808 * (sign atom).toNat := by
  have tail_length : (atom.drop 63).length = 1 := by simp [length_eq]
  obtain ⟨s, hs⟩ := List.length_eq_one_iff.mp tail_length
  have split52 := List.take_append_drop 52 atom
  have split11 := List.take_append_drop 11 (atom.drop 52)
  have split : atom = fraction atom ++ (exponent atom ++ [s]) := by
    simpa only [fraction, exponent, List.drop_drop, hs] using
      (split52.symm.trans (congrArg (fun xs => atom.take 52 ++ xs) split11.symm))
  have sign_eq : sign atom = s := by
    unfold sign
    rw [split]
    simp
  have first := value_take_drop atom 52 (by omega)
  have second := value_take_drop (atom.drop 52) 11 (by simp [length_eq])
  simp only [List.drop_drop, hs, value, Nat.mul_zero, Nat.add_zero] at second
  rw [sign_eq]
  change value atom = value (atom.take 52) +
    4503599627370496 * value ((atom.drop 52).take 11) + 9223372036854775808 * s.toNat
  omega

theorem field_lengths (atom : List Bool) (length_eq : atom.length = 64) :
    (fraction atom).length = 52 ∧ (exponent atom).length = 11 := by
  simp [fraction, exponent, length_eq]

theorem isinf_correct (atom : List Bool) (length_eq : atom.length = 64) :
    floatIsinf atom = isInf (decode atom) := by
  have repr := fields atom length_eq
  obtain ⟨hf, he⟩ := field_lengths atom length_eq
  have bf := value_lt (fraction atom)
  have be := value_lt (exponent atom)
  rw [hf] at bf
  rw [he] at be
  apply Bool.eq_iff_iff.mpr
  simp [floatIsinf, exponentFull, fractionNonzero, fold_or_value, fold_and_value,
    he, isInf, ← BitVec.toNat_inj, magnitude_nat, decode_value atom length_eq]
  omega

theorem isnan_correct (atom : List Bool) (length_eq : atom.length = 64) :
    floatIsnan atom = isNaN (decode atom) := by
  have repr := fields atom length_eq
  obtain ⟨hf, he⟩ := field_lengths atom length_eq
  have bf := value_lt (fraction atom)
  have be := value_lt (exponent atom)
  rw [hf] at bf
  rw [he] at be
  apply Bool.eq_iff_iff.mpr
  simp [floatIsnan, exponentFull, fractionNonzero, fold_or_value, fold_and_value,
    he, isNaN, BitVec.ult_eq_decide, magnitude_nat, decode_value atom length_eq]
  omega

theorem signbit_correct (atom : List Bool) (length_eq : atom.length = 64) :
    sign atom = signBit (decode atom) := by
  have repr := fields atom length_eq
  obtain ⟨hf, he⟩ := field_lengths atom length_eq
  have bf := value_lt (fraction atom)
  have be := value_lt (exponent atom)
  rw [hf] at bf
  rw [he] at be
  apply Bool.eq_iff_iff.mpr
  simp [signBit, BitVec.slt_zero_eq_msb, BitVec.msb_eq_decide, decode_value atom length_eq]
  cases h : sign atom <;> simp_all <;> omega

theorem isfinite_correct (atom : List Bool) (length_eq : atom.length = 64) :
    floatIsfinite atom = finiteRecipe (decode atom) := by
  rw [finiteRecipe, ← isinf_correct atom length_eq, ← isnan_correct atom length_eq]
  unfold floatIsfinite floatIsinf floatIsnan
  cases exponentFull atom <;> cases fractionNonzero atom <;> rfl

theorem isposinf_correct (atom : List Bool) (length_eq : atom.length = 64) :
    floatIsposinf atom = positiveInfinityRecipe (decode atom) := by
  simp only [floatIsposinf, positiveInfinityRecipe, isinf_correct atom length_eq,
    signbit_correct atom length_eq]

theorem isneginf_correct (atom : List Bool) (length_eq : atom.length = 64) :
    floatIsneginf atom = negativeInfinityRecipe (decode atom) := by
  simp only [floatIsneginf, negativeInfinityRecipe, isinf_correct atom length_eq,
    signbit_correct atom length_eq]

theorem logicalNot_correct (atom : List Bool) (length_eq : atom.length = 64) :
    floatLogicalNot atom = logicalNot (decode atom) := by
  have repr := fields atom length_eq
  obtain ⟨hf, he⟩ := field_lengths atom length_eq
  have bf := value_lt (fraction atom)
  have be := value_lt (exponent atom)
  rw [hf] at bf
  rw [he] at be
  apply Bool.eq_iff_iff.mpr
  simp [floatLogicalNot, fractionNonzero, fold_or_value, logicalNot,
    ← BitVec.toNat_inj, magnitude_nat, decode_value atom length_eq]
  omega

-- Literal take/append/singleton models of the four new SK transforms.
-- `zeros` is SK's six doublings of [false]; exponentWidth is eleven trues.
def zeros : List Bool := List.replicate 64 false
def floatWithSign (bit : Bool) (atom : List Bool) : List Bool :=
  fraction atom ++ (exponent atom ++ [bit])
def floatAbsolute (atom : List Bool) : List Bool := floatWithSign false atom
def floatNegative (atom : List Bool) : List Bool := floatWithSign (!sign atom) atom
def floatSignedOne (bit : Bool) : List Bool :=
  zeros.take 52 ++ ((List.replicate 11 true).tail ++ [false, bit])
def floatSign (atom : List Bool) : List Bool :=
  if floatIsnan atom || floatLogicalNot atom then atom else floatSignedOne (sign atom)
def floatImag (_ : List Bool) : List Bool := zeros

theorem value_replicate_false (n : Nat) : value (List.replicate n false) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp [List.replicate_succ, value, ih]

theorem value_replicate_true (n : Nat) : value (List.replicate n true) + 1 = 2^n := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [List.replicate_succ, value, Bool.toNat_true, Nat.pow_succ]; omega

theorem withSign_length (bit : Bool) (atom : List Bool) (length_eq : atom.length = 64) :
    (floatWithSign bit atom).length = 64 := by
  obtain ⟨hf, he⟩ := field_lengths atom length_eq
  simp [floatWithSign, hf, he]

theorem withSign_nat (bit : Bool) (atom : List Bool) (length_eq : atom.length = 64) :
    (decode (floatWithSign bit atom)).toNat =
      (magnitude (decode atom)).toNat + 9223372036854775808 * bit.toNat := by
  have repr := fields atom length_eq
  obtain ⟨hf, he⟩ := field_lengths atom length_eq
  have bf := value_lt (fraction atom)
  have be := value_lt (exponent atom)
  rw [hf] at bf
  rw [he] at be
  rw [decode_value _ (withSign_length bit atom length_eq), magnitude_nat,
    decode_value atom length_eq]
  simp only [floatWithSign, value_append, hf, he, value, Nat.mul_zero,
    Nat.add_zero]
  cases sign atom <;> simp_all <;> omega

theorem absolute_correct (atom : List Bool) (length_eq : atom.length = 64) :
    decode (floatAbsolute atom) = magnitude (decode atom) := by
  apply BitVec.eq_of_toNat_eq
  simpa [floatAbsolute] using withSign_nat false atom length_eq

theorem negative_correct (atom : List Bool) (length_eq : atom.length = 64) :
    decode (floatNegative atom) = decode atom ^^^ signMask := by
  apply BitVec.eq_of_toNat_eq
  simp only [floatNegative, withSign_nat _ atom length_eq, negative_nat,
    signbit_correct atom length_eq]

theorem signedOne_correct (bit : Bool) :
    decode (floatSignedOne bit) =
      (if bit then 0xbff0000000000000 else 0x3ff0000000000000 : Bits) := by
  have length_eq : (floatSignedOne bit).length = 64 := by simp [floatSignedOne, zeros]
  apply BitVec.eq_of_toNat_eq
  rw [decode_value _ length_eq]
  have ones := value_replicate_true 10
  simp only [floatSignedOne, zeros, List.take_replicate, List.tail_replicate,
    value_append, value_replicate_false, List.length_replicate, value,
    Nat.mul_zero, Nat.add_zero]
  cases bit <;> simp_all <;> omega

theorem sign_correct (atom : List Bool) (length_eq : atom.length = 64) :
    decode (floatSign atom) = signBits (decode atom) := by
  have zero_eq : floatLogicalNot atom = (magnitude (decode atom) == 0) := by
    simp [logicalNot_correct atom length_eq, logicalNot, bne]
  unfold floatSign signBits
  rw [isnan_correct atom length_eq, zero_eq]
  split
  · rfl
  · rw [signedOne_correct, signbit_correct atom length_eq]
    apply BitVec.eq_of_toNat_eq
    simp only [BitVec.toNat_or, sign_mask_nat]
    cases signBit (decode atom) <;> decide

theorem imag_correct (atom : List Bool) : decode (floatImag atom) = (0 : Bits) := by
  apply BitVec.eq_of_toNat_eq
  rw [decode_value _ (by simp [floatImag, zeros])]
  exact value_replicate_false 64

theorem transform_lengths (atom : List Bool) (length_eq : atom.length = 64) :
    (floatAbsolute atom).length = 64 ∧ (floatNegative atom).length = 64 ∧
    (floatSign atom).length = 64 ∧ (floatImag atom).length = 64 := by
  refine ⟨withSign_length false atom length_eq, withSign_length _ atom length_eq, ?_, rfl⟩
  unfold floatSign
  split
  · exact length_eq
  · simp [floatSignedOne, zeros]

-- Conversely, every native word supplies such a list. Thus length-64 list
-- quantification excludes no binary64 encoding.
def digits (bits : Bits) : List Bool := List.ofFn (fun i : Fin 64 => bits.getLsbD i)

theorem digits_length (bits : Bits) : (digits bits).length = 64 := by simp [digits]

theorem decode_digits (bits : Bits) : decode (digits bits) = bits := by
  apply BitVec.eq_of_getLsbD_eq_iff.mpr
  intro i hi
  simp only [decode, BitVec.getLsbD_setWidth, BitVec.getLsbD_ofBoolListLE]
  simp only [digits, List.getD_eq_getElem?_getD, List.getElem?_ofFn,
    hi, decide_true, Bool.true_and, ↓reduceDIte, Option.getD_some]

theorem classifiers_correct (bits : Bits) :
    floatIsinf (digits bits) = isInf bits ∧
    floatIsnan (digits bits) = isNaN bits ∧
    sign (digits bits) = signBit bits ∧
    floatIsfinite (digits bits) = finiteRecipe bits ∧
    floatIsposinf (digits bits) = positiveInfinityRecipe bits ∧
    floatIsneginf (digits bits) = negativeInfinityRecipe bits ∧
    floatLogicalNot (digits bits) = logicalNot bits := by
  simpa only [decode_digits] using
    And.intro (isinf_correct _ (digits_length bits))
      (And.intro (isnan_correct _ (digits_length bits))
        (And.intro (signbit_correct _ (digits_length bits))
          (And.intro (isfinite_correct _ (digits_length bits))
            (And.intro (isposinf_correct _ (digits_length bits))
              (And.intro (isneginf_correct _ (digits_length bits))
                (logicalNot_correct _ (digits_length bits)))))))

-- All four output encodings are specified for every one of the 2^64 inputs.
theorem transforms_correct (bits : Bits) :
    decode (floatAbsolute (digits bits)) = magnitude bits ∧
    decode (floatNegative (digits bits)) = bits ^^^ signMask ∧
    decode (floatSign (digits bits)) = signBits bits ∧
    decode (floatImag (digits bits)) = 0 := by
  simpa only [decode_digits] using
    And.intro (absolute_correct _ (digits_length bits))
      (And.intro (negative_correct _ (digits_length bits))
        (And.intro (sign_correct _ (digits_length bits)) (imag_correct _)))

end Constructive

end FloatPredicates

#print axioms FloatPredicates.finite_recipe_correct
#print axioms FloatPredicates.positive_infinity_recipe_correct
#print axioms FloatPredicates.negative_infinity_recipe_correct
#print axioms FloatPredicates.Constructive.isinf_correct
#print axioms FloatPredicates.Constructive.isnan_correct
#print axioms FloatPredicates.Constructive.signbit_correct
#print axioms FloatPredicates.Constructive.isfinite_correct
#print axioms FloatPredicates.Constructive.isposinf_correct
#print axioms FloatPredicates.Constructive.isneginf_correct
#print axioms FloatPredicates.Constructive.logicalNot_correct
#print axioms FloatPredicates.Constructive.classifiers_correct
#print axioms FloatPredicates.Constructive.absolute_correct
#print axioms FloatPredicates.Constructive.negative_correct
#print axioms FloatPredicates.Constructive.sign_correct
#print axioms FloatPredicates.Constructive.imag_correct
#print axioms FloatPredicates.Constructive.transform_lengths
#print axioms FloatPredicates.Constructive.transforms_correct
