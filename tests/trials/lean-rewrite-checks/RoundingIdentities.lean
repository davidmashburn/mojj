import Absolute

/-!
Binary64 reference algorithms for the Mojj phrases

    ceil  = negate of numpy.floor of negate
    trunc = (numpy.floor of numpy.absolute) numpy.copysign right

All 2^64 encodings are admitted. The references round by inspecting the biased
exponent and clearing/incrementing the discarded fraction bits, independently
of either phrase. Sign is reattached explicitly, preserving both zero signs.
Infinities remain unchanged. NaNs are quieted by setting fraction bit 51.
Their sign and remaining 51 payload bits are preserved.

The bit identities hold for these reference algorithms. The theorems for an
external `numpyFloor` have an explicit refinement contract, including that NaN
policy. This is not a proof that NumPy, Mojo, LLVM or hardware satisfies the
contract. In particular, exception flags, signaling behavior, bitcasts, dtype
and shape dispatch, and evaluation order are outside the model. No native
floating arithmetic, custom axioms or proof holes are used. Runtime
refinement and real-number correctness of the reference algorithms are
separate obligations.
-/
namespace RoundingIdentities

open TypedNegation (Bits signMask magnitudeMask floatNegBody)
open NegateCopysign (copySign)

abbrev Magnitude := BitVec 63

def fractionMask : Magnitude := 0x000fffffffffffff
def payloadMask : Magnitude := 0x0007ffffffffffff
def quietBit : Magnitude := 0x0008000000000000
def positiveOne : Magnitude := 0x3ff0000000000000

structure Fields where
  negative : Bool
  magnitude : Magnitude
  deriving DecidableEq

def decode (x : Bits) : Fields := ⟨x.msb, x.setWidth 63⟩
def encode (x : Fields) : Bits :=
  BitVec.cons x.negative x.magnitude

def absoluteBits (x : Bits) : Bits := x &&& magnitudeMask

def negateFields (x : Fields) : Fields := ⟨!x.negative, x.magnitude⟩
def absoluteFields (x : Fields) : Fields := ⟨false, x.magnitude⟩
def copySignFields (magnitude sign : Fields) : Fields :=
  ⟨sign.negative, magnitude.magnitude⟩

@[simp] theorem decode_encode (x : Fields) : decode (encode x) = x := by
  cases x with
  | mk negative magnitude => simp only [decode, encode, BitVec.msb_cons, BitVec.setWidth_cons]

@[simp] theorem encode_decode (x : Bits) : encode (decode x) = x := by
  exact BitVec.cons_msb_setWidth x

@[simp] theorem decode_negate (x : Bits) :
    decode (floatNegBody x) = negateFields (decode x) := by
  have hs : signMask.msb = true := rfl
  have hm : signMask.setWidth 63 = 0#63 := rfl
  simp only [decode, floatNegBody, negateFields, BitVec.msb_xor,
    BitVec.setWidth_xor, hs, hm, Bool.xor_true, BitVec.xor_zero]

@[simp] theorem decode_absolute (x : Bits) :
    decode (absoluteBits x) = absoluteFields (decode x) := by
  have hs : magnitudeMask.msb = false := rfl
  have hm : magnitudeMask.setWidth 63 = BitVec.allOnes 63 := rfl
  simp only [decode, absoluteBits, absoluteFields, BitVec.msb_and,
    BitVec.setWidth_and, hs, hm, Bool.and_false, BitVec.and_allOnes]

@[simp] theorem encode_negate (x : Fields) :
    floatNegBody (encode x) = encode (negateFields x) := by
  cases x with
  | mk negative magnitude =>
    change BitVec.cons negative magnitude ^^^ BitVec.cons true (0#63) =
      BitVec.cons (!negative) magnitude
    simp only [BitVec.cons_xor_cons, BitVec.xor_zero, Bool.xor_true]

@[simp] theorem decode_copySign (magnitude sign : Bits) :
    decode (copySign magnitude sign) =
      copySignFields (decode magnitude) (decode sign) := by
  have hs : signMask.msb = true := rfl
  have hm : signMask.setWidth 63 = 0#63 := rfl
  have hns : magnitudeMask.msb = false := rfl
  have hnm : magnitudeMask.setWidth 63 = BitVec.allOnes 63 := rfl
  simp only [decode, copySign, copySignFields, BitVec.msb_or, BitVec.msb_and,
    BitVec.setWidth_or, BitVec.setWidth_and, hs, hm, hns, hnm, Bool.and_false,
    Bool.and_true, Bool.false_or, BitVec.and_allOnes, BitVec.and_zero, BitVec.or_zero]

@[simp] theorem copySign_encode (magnitude : Fields) (sign : Bits) :
    copySign (encode magnitude) sign =
      encode (copySignFields magnitude (decode sign)) := by
  rw [← encode_decode (copySign (encode magnitude) sign)]
  simp only [decode_copySign, decode_encode]

def exponent (m : Magnitude) : Nat := m.toNat / 2^52
def fraction (m : Magnitude) : Magnitude := m &&& fractionMask
def isFinite (x : Bits) : Prop := exponent (decode x).magnitude ≠ 2047
def isInfinity (x : Bits) : Prop :=
  exponent (decode x).magnitude = 2047 ∧ fraction (decode x).magnitude = 0
def isNaN (x : Bits) : Prop :=
  exponent (decode x).magnitude = 2047 ∧ fraction (decode x).magnitude ≠ 0

def quietMagnitude (m : Magnitude) : Magnitude := m ||| quietBit
def quietNaN (x : Bits) : Bits :=
  encode ⟨(decode x).negative, quietMagnitude (decode x).magnitude⟩

-- Below one, return zero or one. At/above 2^52, every finite value is already
-- integral. Otherwise `step` is one unit in the last retained fraction bit.
def step (m : Magnitude) : Nat := 2 ^ (1075 - exponent m)
def chopped (m : Magnitude) : Nat := m.toNat / step m * step m

def lowerMagnitude (m : Magnitude) : Magnitude :=
  if exponent m = 2047 then
    if fraction m = 0 then m else quietMagnitude m
  else if exponent m < 1023 then 0
  else if 1075 ≤ exponent m then m
  else BitVec.ofNat 63 (chopped m)

def upperMagnitude (m : Magnitude) : Magnitude :=
  if exponent m = 2047 then
    if fraction m = 0 then m else quietMagnitude m
  else if exponent m < 1023 then (if m = 0 then 0 else positiveOne)
  else if 1075 ≤ exponent m then m
  else BitVec.ofNat 63
    (chopped m + if m.toNat % step m = 0 then 0 else step m)

-- These are direct sign/magnitude rounding algorithms, not the two phrases.
def floorFields (x : Fields) : Fields :=
  ⟨x.negative, if x.negative then upperMagnitude x.magnitude
                else lowerMagnitude x.magnitude⟩
def ceilFields (x : Fields) : Fields :=
  ⟨x.negative, if x.negative then lowerMagnitude x.magnitude
                else upperMagnitude x.magnitude⟩
def truncFields (x : Fields) : Fields :=
  ⟨x.negative, lowerMagnitude x.magnitude⟩

def floorReference (x : Bits) : Bits := encode (floorFields (decode x))
def ceilReference (x : Bits) : Bits := encode (ceilFields (decode x))
def truncReference (x : Bits) : Bits := encode (truncFields (decode x))

def ceilBody (numpyFloor : Bits → Bits) (x : Bits) : Bits :=
  floatNegBody (numpyFloor (floatNegBody x))
def truncBody (numpyFloor : Bits → Bits) (x : Bits) : Bits :=
  copySign (numpyFloor (absoluteBits x)) x

theorem ceil_fields (x : Fields) :
    negateFields (floorFields (negateFields x)) = ceilFields x := by
  cases x with
  | mk negative magnitude => cases negative <;> rfl

theorem trunc_fields (x : Fields) :
    copySignFields (floorFields (absoluteFields x)) x = truncFields x := rfl

theorem ceil_reference (x : Bits) :
    ceilBody floorReference x = ceilReference x := by
  simp only [ceilBody, floorReference, decode_negate, encode_negate,
    ceil_fields, ceilReference]

theorem trunc_reference (x : Bits) :
    truncBody floorReference x = truncReference x := by
  simp only [truncBody, floorReference, decode_absolute, copySign_encode,
    trunc_fields, truncReference]

theorem finite_negate (x : Bits) : isFinite (floatNegBody x) ↔ isFinite x := by
  simp only [isFinite, decode_negate, negateFields]

theorem finite_absolute (x : Bits) : isFinite (absoluteBits x) ↔ isFinite x := by
  simp only [isFinite, decode_absolute, absoluteFields]

-- Finite inputs need no assumptions about either exceptional class.
theorem ceil_finite (numpyFloor : Bits → Bits)
    (finiteFloor : ∀ y, isFinite y → numpyFloor y = floorReference y)
    (x : Bits) (finite : isFinite x) :
    ceilBody numpyFloor x = ceilReference x := by
  rw [ceilBody, finiteFloor (floatNegBody x) ((finite_negate x).2 finite)]
  exact ceil_reference x

theorem trunc_finite (numpyFloor : Bits → Bits)
    (finiteFloor : ∀ y, isFinite y → numpyFloor y = floorReference y)
    (x : Bits) (finite : isFinite x) :
    truncBody numpyFloor x = truncReference x := by
  rw [truncBody, finiteFloor (absoluteBits x) ((finite_absolute x).2 finite)]
  exact trunc_reference x

theorem references_preserve_sign (x : Bits) :
    (decode (floorReference x)).negative = (decode x).negative ∧
    (decode (ceilReference x)).negative = (decode x).negative ∧
    (decode (truncReference x)).negative = (decode x).negative := by
  simp only [floorReference, ceilReference, truncReference, decode_encode,
    floorFields, ceilFields, truncFields, and_self]

theorem references_quiet_nan (x : Bits) (h : isNaN x) :
    floorReference x = quietNaN x ∧ ceilReference x = quietNaN x ∧
    truncReference x = quietNaN x := by
  obtain ⟨he, hf⟩ := h
  simp only [floorReference, ceilReference, truncReference, floorFields,
    ceilFields, truncFields, lowerMagnitude, upperMagnitude, he, hf,
    ite_true, ite_false, ite_self, quietNaN, and_self]

theorem quiet_nan_sign_payload (x : Bits) :
    (decode (quietNaN x)).negative = (decode x).negative ∧
    ((decode (quietNaN x)).magnitude &&& payloadMask) =
      ((decode x).magnitude &&& payloadMask) ∧
    ((decode (quietNaN x)).magnitude &&& quietBit) = quietBit := by
  simp only [quietNaN, decode_encode, quietMagnitude]
  constructor
  · trivial
  · constructor
    · have disjoint : quietBit &&& payloadMask = 0#63 := rfl
      rw [BitVec.and_or_distrib_right, disjoint, BitVec.or_zero]
    · apply BitVec.eq_of_getElem_eq
      intro i hi
      simp only [BitVec.getElem_or, BitVec.getElem_and]
      cases (decode x).magnitude[i] <;> cases quietBit[i] <;> rfl

theorem references_preserve_infinity (x : Bits) (h : isInfinity x) :
    floorReference x = x ∧ ceilReference x = x ∧ truncReference x = x := by
  obtain ⟨he, hf⟩ := h
  have hl : lowerMagnitude (decode x).magnitude = (decode x).magnitude := by
    simp only [lowerMagnitude, he, hf, ite_true]
  have hu : upperMagnitude (decode x).magnitude = (decode x).magnitude := by
    simp only [upperMagnitude, he, hf, ite_true]
  simp only [floorReference, ceilReference, truncReference, floorFields,
    ceilFields, truncFields, hl, hu, ite_self, and_self]
  exact encode_decode x

theorem references_preserve_signed_zero :
    (∀ x ∈ ([0x0000000000000000, 0x8000000000000000] : List Bits),
      floorReference x = x ∧ ceilReference x = x ∧ truncReference x = x) := by
  intro x hx
  simp at hx
  rcases hx with rfl | rfl <;> decide

-- A foreign floor primitive must satisfy finite rounding, infinity identity,
-- and this exact quiet-NaN sign/payload convention to obtain an all-word law.
structure FloorContract (numpyFloor : Bits → Bits) : Prop where
  finite : ∀ x, isFinite x → numpyFloor x = floorReference x
  infinity : ∀ x, isInfinity x → numpyFloor x = x
  nan : ∀ x, isNaN x → numpyFloor x = quietNaN x

theorem floor_reference_contract : FloorContract floorReference where
  finite := fun _ _ => rfl
  infinity := fun x h => (references_preserve_infinity x h).1
  nan := fun x h => (references_quiet_nan x h).1

theorem FloorContract.reference (numpyFloor : Bits → Bits)
    (contract : FloorContract numpyFloor) (x : Bits) :
    numpyFloor x = floorReference x := by
  by_cases he : exponent (decode x).magnitude = 2047
  · by_cases hf : fraction (decode x).magnitude = 0
    · exact (contract.infinity x ⟨he, hf⟩).trans
        (references_preserve_infinity x ⟨he, hf⟩).1.symm
    · exact (contract.nan x ⟨he, hf⟩).trans
        (references_quiet_nan x ⟨he, hf⟩).1.symm
  · exact contract.finite x he

theorem ceil_from_numpy_floor (numpyFloor : Bits → Bits)
    (contract : FloorContract numpyFloor) (x : Bits) :
    ceilBody numpyFloor x = ceilReference x := by
  rw [ceilBody, contract.reference numpyFloor]
  exact ceil_reference x

theorem trunc_from_numpy_floor (numpyFloor : Bits → Bits)
    (contract : FloorContract numpyFloor) (x : Bits) :
    truncBody numpyFloor x = truncReference x := by
  rw [truncBody, contract.reference numpyFloor]
  exact trunc_reference x

-- Exact word checks cover both signs, a fraction-bit carry, both smallest
-- subnormals, infinities, a signaling payload, and an existing quiet payload.
example : floorReference 0x3ff4000000000000 = 0x3ff0000000000000 ∧
    ceilReference 0x3ff4000000000000 = 0x4000000000000000 ∧
    truncReference 0xbff4000000000000 = 0xbff0000000000000 := by decide
example : floorReference 0xbff4000000000000 = 0xc000000000000000 ∧
    ceilReference 0xbff4000000000000 = 0xbff0000000000000 := by decide
example : ceilReference 0x3fffffffffffffff = 0x4000000000000000 ∧
    floorReference 0xbfffffffffffffff = 0xc000000000000000 := by decide
example : ceilReference 0x0000000000000001 = 0x3ff0000000000000 ∧
    floorReference 0x8000000000000001 = 0xbff0000000000000 ∧
    ceilReference 0x8000000000000001 = 0x8000000000000000 ∧
    truncReference 0x8000000000000001 = 0x8000000000000000 := by decide
example : floorReference 0x4330000000000001 = 0x4330000000000001 ∧
    ceilReference 0xffefffffffffffff = 0xffefffffffffffff := by decide
example : ceilReference 0x7ff0000000000000 = 0x7ff0000000000000 ∧
    truncReference 0xfff0000000000000 = 0xfff0000000000000 := by decide
example : floorReference 0xfff000000000002a = 0xfff800000000002a ∧
    ceilReference 0xfff000000000002a = 0xfff800000000002a ∧
    truncReference 0xfff800000000002a = 0xfff800000000002a := by decide

-- Expand both phrases through their own derived operations.
theorem ceil_expanded (numpyFloor : Bits → Bits) (contract : FloorContract numpyFloor)
    (subtract : Bits → Bits → Bits) (laws : NegateCopysign.UnitSubtractionLaws subtract)
    (x : Bits) :
    NegateCopysign.floatNegate subtract
      (numpyFloor (NegateCopysign.floatNegate subtract x)) = ceilReference x := by
  rw [NegateCopysign.float_negate_body subtract laws,
    NegateCopysign.float_negate_body subtract laws]
  exact ceil_from_numpy_floor numpyFloor contract x

theorem trunc_expanded (numpyFloor : Bits → Bits) (contract : FloorContract numpyFloor)
    (x : Bits) :
    copySign (numpyFloor (Absolute.floatCandidate x)) x = truncReference x := by
  rw [Absolute.float_candidate_eq_clear_sign]
  exact trunc_from_numpy_floor numpyFloor contract x

end RoundingIdentities

#print axioms RoundingIdentities.ceil_expanded
#print axioms RoundingIdentities.trunc_expanded

#print axioms RoundingIdentities.ceil_reference
#print axioms RoundingIdentities.trunc_reference
#print axioms RoundingIdentities.ceil_finite
#print axioms RoundingIdentities.trunc_finite
#print axioms RoundingIdentities.references_preserve_sign
#print axioms RoundingIdentities.references_quiet_nan
#print axioms RoundingIdentities.quiet_nan_sign_payload
#print axioms RoundingIdentities.references_preserve_infinity
#print axioms RoundingIdentities.references_preserve_signed_zero
#print axioms RoundingIdentities.floor_reference_contract
#print axioms RoundingIdentities.ceil_from_numpy_floor
#print axioms RoundingIdentities.trunc_from_numpy_floor
