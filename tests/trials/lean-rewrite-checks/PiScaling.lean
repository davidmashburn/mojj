import Rounding

/-!
Ideal binary64 rounding of the two degree/radian scale factors.

`bits` is an unsigned encoding. For positive normal binary64 values its
significand is 2^52 + the low 52 bits and its power is exponent - 1075.
`numerator` / `denominator` decode that exact value using natural numbers.
The rounder covers positive normal results with exponent <= 1075.
`InBinade` checks the exact quotient really lies in the chosen binade.
Within that binade, rounding is nearest-even rounding of the significand.
Both concrete results are interior normal values and have no midpoint tie.

The input is the stored approximation to pi. The model covers ideal
rounded values. Hardware flags, decimal parsing, multiplication recipes,
reassociation and compiler behavior are outside its scope.
-/
namespace PiScaling

def fraction (bits : Nat) := bits % 2^52
def exponent (bits : Nat) := bits / 2^52 % 2^11
def significand (bits : Nat) := 2^52 + fraction bits
abbrev PositiveNormal (bits : Nat) : Prop :=
  bits < 2^63 ∧ 0 < exponent bits ∧ exponent bits < 2047
def numerator (bits : Nat) := significand bits * 2^(exponent bits - 1075)
def denominator (bits : Nat) := 2^(1075 - exponent bits)

def piBits : Nat := 0x400921fb54442d18
def radiansBits : Nat := 0x3f91df46a2529d39
def degreesBits : Nat := 0x404ca5dc1a63c1f8

-- A positive normal with unbiased power -k has exact value m / 2^k.
abbrev Decodes (bits m k : Nat) : Prop :=
  PositiveNormal bits ∧ exponent bits + k = 1075 ∧
  significand bits = m ∧ numerator bits = m ∧ denominator bits = 2^k

theorem decoded_literals :
    Decodes piBits 7074237752028440 51 ∧
    Decodes radiansBits 5030569068109113 58 ∧
    Decodes degreesBits 8063664102031864 47 := by decide

-- All neighbors used by the strict midpoint certificates are in the same
-- binade. In particular, these are actual adjacent binary64 encodings.
abbrev InteriorNeighbors (bits : Nat) : Prop :=
  PositiveNormal (bits - 1) ∧ PositiveNormal bits ∧ PositiveNormal (bits + 1) ∧
  exponent (bits - 1) = exponent bits ∧ exponent (bits + 1) = exponent bits ∧
  significand (bits - 1) + 1 = significand bits ∧
  significand bits + 1 = significand (bits + 1)

theorem adjacent_encodings :
    InteriorNeighbors radiansBits ∧ InteriorNeighbors degreesBits := by decide

def scale (e : Nat) := 2^(1075 - e)
def scaled (n e : Nat) := n * scale e
def roundedSignificand (n d e : Nat) :=
  (Rounding.rounded Rounding.roundEven false
    (scaled n e / d) (scaled n e % d) d).magnitude
def roundAtExponent (n d e : Nat) :=
  e * 2^52 + (roundedSignificand n d e - 2^52)

abbrev InBinade (n d e : Nat) : Prop :=
  0 < d ∧ 0 < e ∧ e ≤ 1075 ∧
  2^52 * d ≤ scaled n e ∧ scaled n e < 2^53 * d

-- Strict open midpoint inequalities, with denominators multiplied out.
-- For these interior results, one ULP is exactly 1 / scale e.
abbrev StrictCell (n d e m : Nat) : Prop :=
  (2*m - 1) * d < 2 * scaled n e ∧ 2 * scaled n e < (2*m + 1) * d
abbrev NoTie (n d e : Nat) : Prop := 2 * (scaled n e % d) ≠ d

-- This connects the quantizer to the existing all-integer distance spec,
-- including candidates beyond the two neighboring significands.
theorem roundedSignificand_nearest (n d e : Nat) (hd : 0 < d) :
    Rounding.NearestSpec (scaled n e) d (roundedSignificand n d e) := by
  have h := Rounding.roundEven_nearest false (scaled n e / d)
    (scaled n e % d) d hd (Nat.mod_lt _ hd)
  have split : Rounding.numerator false (scaled n e / d) (scaled n e % d) d =
      (scaled n e : Int) := by
    simp only [Rounding.numerator, Bool.false_eq_true, ite_false]
    rw [← Int.natCast_mul, ← Int.natCast_add, Nat.mul_comm, Nat.add_comm]
    exact congrArg Int.ofNat (Nat.mod_add_div (scaled n e) d)
  rw [split] at h
  exact h

-- pi/180 = numerator pi / (180 * denominator pi), exactly.
theorem pi_div_180_rounds :
    InBinade (numerator piBits) (180 * denominator piBits) (exponent radiansBits) ∧
    StrictCell (numerator piBits) (180 * denominator piBits)
      (exponent radiansBits) (significand radiansBits) ∧
    NoTie (numerator piBits) (180 * denominator piBits) (exponent radiansBits) ∧
    roundAtExponent (numerator piBits) (180 * denominator piBits)
      (exponent radiansBits) = 0x3f91df46a2529d39 := by decide

-- 180/pi = (180 * denominator pi) / numerator pi, exactly.
theorem one_eighty_div_pi_rounds :
    InBinade (180 * denominator piBits) (numerator piBits) (exponent degreesBits) ∧
    StrictCell (180 * denominator piBits) (numerator piBits)
      (exponent degreesBits) (significand degreesBits) ∧
    NoTie (180 * denominator piBits) (numerator piBits) (exponent degreesBits) ∧
    roundAtExponent (180 * denominator piBits) (numerator piBits)
      (exponent degreesBits) = 0x404ca5dc1a63c1f8 := by decide

theorem pi_div_180_nearest :
    Rounding.NearestSpec
      (scaled (numerator piBits) (exponent radiansBits))
      (180 * denominator piBits) (significand radiansBits) := by
  have h := roundedSignificand_nearest (numerator piBits)
    (180 * denominator piBits) (exponent radiansBits) (by decide)
  have result : roundedSignificand (numerator piBits) (180 * denominator piBits)
      (exponent radiansBits) = significand radiansBits := by decide
  rw [result] at h
  exact h

theorem one_eighty_div_pi_nearest :
    Rounding.NearestSpec
      (scaled (180 * denominator piBits) (exponent degreesBits))
      (numerator piBits) (significand degreesBits) := by
  have h := roundedSignificand_nearest (180 * denominator piBits)
    (numerator piBits) (exponent degreesBits) (by decide)
  have result : roundedSignificand (180 * denominator piBits) (numerator piBits)
      (exponent degreesBits) = significand degreesBits := by decide
  rw [result] at h
  exact h

-- Exact offsets in units of the target binade's ULP: -1/9 and
-- +6114003250744/176855943800711, respectively. These are integer identities.
theorem exact_ulp_offsets :
    9 * scaled (numerator piBits) (exponent radiansBits) =
      (9 * significand radiansBits - 1) * (180 * denominator piBits) ∧
    176855943800711 * scaled (180 * denominator piBits) (exponent degreesBits) =
      (176855943800711 * significand degreesBits + 6114003250744) *
        numerator piBits := by decide

end PiScaling

#print axioms PiScaling.decoded_literals
#print axioms PiScaling.adjacent_encodings
#print axioms PiScaling.roundedSignificand_nearest
#print axioms PiScaling.pi_div_180_rounds
#print axioms PiScaling.one_eighty_div_pi_rounds
#print axioms PiScaling.pi_div_180_nearest
#print axioms PiScaling.one_eighty_div_pi_nearest
#print axioms PiScaling.exact_ulp_offsets
