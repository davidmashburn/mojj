import FmodBits
import FmodPack

/-!
Raw-field entry and dispatch for the finite binary64 remainder circuit in
`primitive-basis/constructive/arrays.sk`. Inputs and the returned answer are
64-bit patterns. The source's fraction/exponent extraction, effective exponent,
hidden significand bit, absolute-value comparison, and reversed 53-bit prefix
are modeled explicitly; the loop and packing use `FmodBits`' fixed-width model.

Magnitudes are exact natural numbers in the common unit 2^(-1075). The sign
bit is retained separately, including signed zero. This is a manually related
finite circuit model, not a proof of Scott-list/SK evaluation, compilation,
native Float64 bitcasts or fmod, exception flags, shape/dtype validation, or the
recorded intermediate-state list. Nonfinite inputs and zero divisors are outside
the correctness theorem.
-/
namespace FmodFields

open FmodBits (Work Exponent)

abbrev Raw := BitVec 64

def fraction (bits : Raw) : BitVec 52 := bits.setWidth 52
def exponent (bits : Raw) : Exponent := bits.extractLsb' 52 11

def subnormalOrZero (bits : Raw) : Bool := !FmodBits.anyBit (exponent bits)

def effectiveExponent (bits : Raw) : Exponent :=
  if subnormalOrZero bits then FmodBits.inc 0#11 else exponent bits

/-- Two high zero bits and the conditional hidden bit give exactly 55 bits. -/
def significand (bits : Raw) : Work :=
  (0#2 ++ BitVec.ofBool (!subnormalOrZero bits)) ++ fraction bits

def absolute (bits : Raw) : Raw := 0#1 ++ bits.setWidth 63

def lessMagnitude (x y : Raw) : Bool :=
  CheckedAddition.lessBit (absolute x) (absolute y)

def magnitude (bits : Raw) : Nat :=
  FmodPack.decodedMagnitude (FmodBits.decodePacket bits)

def Finite (bits : Raw) : Prop := (exponent bits).toNat ≤ 2046
def Nonzero (bits : Raw) : Prop := (bits.setWidth 63).toNat ≠ 0

theorem subnormalOrZero_iff (bits : Raw) :
    subnormalOrZero bits = true ↔ (exponent bits).toNat = 0 := by
  simp [subnormalOrZero, FmodBits.anyBit, ← BitVec.toNat_inj]

theorem effectiveExponent_toNat (bits : Raw) :
    (effectiveExponent bits).toNat =
      if (exponent bits).toNat = 0 then 1 else (exponent bits).toNat := by
  have zero := subnormalOrZero_iff bits
  unfold effectiveExponent
  split <;> simp_all [FmodBits.inc_eq_add]

theorem significand_toNat (bits : Raw) :
    (significand bits).toNat = (fraction bits).toNat +
      if (exponent bits).toNat = 0 then 0 else 2 ^ 52 := by
  have zero := subnormalOrZero_iff bits
  simp only [significand, BitVec.toNat_append_eq_mul_add, BitVec.toNat_ofNat,
    BitVec.toNat_ofBool, Nat.zero_mod, Nat.zero_mul, Nat.zero_add]
  cases h : subnormalOrZero bits <;> simp_all <;> omega

theorem fields_decode (bits : Raw) :
    (significand bits).toNat = FmodPack.decodedSignificand (FmodBits.decodePacket bits) ∧
    (effectiveExponent bits).toNat =
      FmodPack.effectiveExponent (FmodBits.decodePacket bits) := by
  constructor
  · change (significand bits).toNat = (fraction bits).toNat +
      if (exponent bits).toNat = 0 then 0 else 2 ^ 52
    exact significand_toNat bits
  · change (effectiveExponent bits).toNat =
      if (exponent bits).toNat = 0 then 1 else (exponent bits).toNat
    exact effectiveExponent_toNat bits

theorem magnitude_fields (bits : Raw) :
    magnitude bits = (significand bits).toNat * 2 ^ (effectiveExponent bits).toNat := by
  simp only [magnitude, FmodPack.decodedMagnitude, (fields_decode bits).1,
    (fields_decode bits).2]

theorem field_bounds (bits : Raw) :
    (fraction bits).toNat < 2 ^ 52 ∧ (significand bits).toNat < 2 ^ 53 ∧
      1 ≤ (effectiveExponent bits).toNat ∧
      ((significand bits).toNat < 2 ^ 52 ↔ subnormalOrZero bits = true) := by
  have fractionBound := (fraction bits).isLt
  rw [significand_toNat, effectiveExponent_toNat, subnormalOrZero_iff]
  split <;> omega

theorem effective_finite {bits : Raw} (finite : Finite bits) :
    (effectiveExponent bits).toNat ≤ 2046 := by
  rw [effectiveExponent_toNat]
  unfold Finite at finite
  split <;> omega

theorem decode_valid {bits : Raw} (finite : Finite bits) :
    FmodPack.Valid (FmodBits.decodePacket bits) := by
  exact ⟨(fraction bits).isLt, finite⟩

theorem encode_decode (bits : Raw) :
    FmodBits.encodePacket (FmodBits.decodePacket bits) = bits := by
  simp only [FmodBits.encodePacket, FmodBits.decodePacket, BitVec.ofNat_toNat]
  bv_decide

theorem magnitude_key (bits : Raw) :
    (bits.setWidth 63).toNat = (exponent bits).toNat * 2 ^ 52 + (fraction bits).toNat := by
  have fields : bits.setWidth 63 = exponent bits ++ fraction bits := by
    unfold exponent fraction
    bv_decide
  rw [fields, BitVec.toNat_append_eq_mul_add]

theorem nonzero_significand {bits : Raw} (nonzero : Nonzero bits) :
    0 < (significand bits).toNat := by
  have key := magnitude_key bits
  rw [significand_toNat]
  unfold Nonzero at nonzero
  split <;> omega

/-- A concrete least-significant-first list, with its length enforced by the
fixed-width input. `highFirst` below literally reverses its first 53 entries. -/
def lowBits (bits : BitVec width) : List Bool :=
  List.ofFn (fun i : Fin width => bits.getLsbD i)

def highFirst (bits : Raw) : List Bool :=
  ((lowBits (significand bits)).take 53).reverse

private theorem readBits_append_bit (accumulator : Nat) (bits : List Bool) (bit : Bool) :
    Fmod.readBits accumulator (bits ++ [bit]) =
      2 * Fmod.readBits accumulator bits + bit.toNat := by
  induction bits generalizing accumulator with
  | nil => rfl
  | cons head rest ih => exact ih _

theorem readBits_reverse (bits : List Bool) :
    Fmod.readBits 0 bits.reverse = (BitVec.ofBoolListLE bits).toNat := by
  induction bits with
  | nil => rfl
  | cons bit rest ih =>
      simp only [List.reverse_cons, readBits_append_bit, BitVec.ofBoolListLE,
        BitVec.toNat_concat, ih, Nat.mul_comm]

theorem highFirst_length (bits : Raw) : (highFirst bits).length = 53 := by
  simp [highFirst, lowBits]

theorem highFirst_read (bits : Raw) :
    Fmod.readBits 0 (highFirst bits) = (significand bits).toNat := by
  rw [highFirst, readBits_reverse]
  have length : ((lowBits (significand bits)).take 53).length = 53 := by
    simp [lowBits]
  have decoded : (BitVec.ofBoolListLE ((lowBits (significand bits)).take 53)).cast length =
      (significand bits).setWidth 53 := by
    apply BitVec.eq_of_getLsbD_eq_iff.mpr
    intro i bound
    rw [BitVec.getLsbD_cast, BitVec.getLsbD_ofBoolListLE]
    rw [List.getD_eq_getElem?_getD, List.getElem?_take_of_lt bound]
    simp only [lowBits, List.getElem?_ofFn, dite_eq_left (by omega : i < 55),
      Option.getD_some, BitVec.getLsbD_setWidth, bound, decide_true, Bool.true_and]
  have numeric := congrArg BitVec.toNat decoded
  simp only [BitVec.toNat_cast, BitVec.toNat_setWidth] at numeric
  rw [numeric, Nat.mod_eq_of_lt (field_bounds bits).2.1]

private theorem exponent_lt_magnitude {x y : Raw}
    (ordered : (exponent x).toNat < (exponent y).toNat) : magnitude x < magnitude y := by
  have yNonzero : (exponent y).toNat ≠ 0 := by omega
  have normalY : Fmod.Normalized 52 (significand y).toNat := by
    have fractionBound := (fraction y).isLt
    rw [significand_toNat, ite_eq_right yNonzero]
    constructor <;> omega
  rw [magnitude_fields, magnitude_fields]
  by_cases same : (effectiveExponent x).toNat = (effectiveExponent y).toNat
  · have xZero : (exponent x).toNat = 0 := by
      rw [effectiveExponent_toNat, effectiveExponent_toNat] at same
      split at same <;> omega
    have small : (significand x).toNat < (significand y).toNat := by
      have fractionBound := (fraction x).isLt
      rw [significand_toNat, ite_eq_left xZero]
      have lower := normalY.1
      omega
    rw [same]
    exact Nat.mul_lt_mul_of_pos_right small (Nat.two_pow_pos _)
  · apply Fmod.smaller_exponent (field_bounds x).2.1 normalY
    rw [effectiveExponent_toNat, effectiveExponent_toNat] at same ⊢
    rw [ite_eq_right yNonzero] at same ⊢
    by_cases zero : (exponent x).toNat = 0 <;> simp_all
    omega

private theorem equal_exponent_magnitude {x y : Raw}
    (same : (exponent x).toNat = (exponent y).toNat) :
    magnitude x < magnitude y ↔ (fraction x).toNat < (fraction y).toNat := by
  rw [magnitude_fields, magnitude_fields, significand_toNat, significand_toNat,
    effectiveExponent_toNat, effectiveExponent_toNat, same]
  exact (Nat.mul_lt_mul_right (Nat.two_pow_pos _)).trans (by omega)

theorem magnitude_order (x y : Raw) :
    (x.setWidth 63).toNat < (y.setWidth 63).toNat ↔ magnitude x < magnitude y := by
  rw [magnitude_key, magnitude_key]
  have fractionX := (fraction x).isLt
  have fractionY := (fraction y).isLt
  rcases Nat.lt_trichotomy (exponent x).toNat (exponent y).toNat with order | same | order
  · have result := exponent_lt_magnitude order
    constructor <;> intro <;> first | exact result | omega
  · rw [equal_exponent_magnitude same]
    omega
  · have result := exponent_lt_magnitude order
    constructor <;> intro <;> omega

theorem absolute_toInt (bits : Raw) :
    (absolute bits).toInt = ((bits.setWidth 63).toNat : Int) := by
  have bound : (absolute bits).toNat < 2 ^ 63 := by
    simpa [absolute, BitVec.toNat_append_eq_mul_add] using (bits.setWidth 63).isLt
  rw [BitVec.toInt_eq_toNat_of_lt (by omega : 2 * (absolute bits).toNat < 2 ^ 64)]
  simp [absolute]

theorem lessMagnitude_iff (x y : Raw) :
    lessMagnitude x y = true ↔ magnitude x < magnitude y := by
  rw [lessMagnitude, CheckedAddition.lessBit_iff, absolute_toInt, absolute_toInt]
  exact (Int.ofNat_lt).trans (magnitude_order x y)

theorem effective_of_subnormal {bits : Raw}
    (subnormal : (significand bits).toNat < 2 ^ 52) :
    (effectiveExponent bits).toNat = 1 := by
  have zero := (subnormalOrZero_iff bits).mp ((field_bounds bits).2.2.2.mp subnormal)
  rw [effectiveExponent_toNat, ite_eq_left zero]

/-- `startRemainder` projects the prefix's work states away and retains the
working accumulator handed to `reduceGap`. -/
def start (x y : Raw) : Work :=
  if subnormalOrZero y then
    FmodBits.reducePrefix (significand y) 0#55 (highFirst x)
  else significand x

theorem start_toNat {x y : Raw} (positive : 0 < (significand y).toNat) :
    (start x y).toNat = Fmod.start 52 (significand y).toNat (highFirst x) := by
  have divisorBound := (field_bounds y).2.1
  have criterion := (field_bounds y).2.2.2
  by_cases subnormal : subnormalOrZero y = true
  · rw [start, ite_eq_left subnormal, Fmod.start, ite_eq_left (criterion.mpr subnormal)]
    exact FmodBits.reducePrefix_eq_bitPrefix positive divisorBound
      (by simpa using positive) (highFirst x)
  · rw [start, ite_eq_right subnormal, Fmod.start,
      ite_eq_right (fun h => subnormal (criterion.mp h)), highFirst_read]

theorem start_bound {x y : Raw} (positive : 0 < (significand y).toNat) :
    (start x y).toNat < 2 * (significand y).toNat := by
  rw [start_toNat positive, Fmod.start]
  split
  · have := Fmod.prefix_lt positive (highFirst x)
    omega
  · rw [highFirst_read]
    exact Fmod.normalized_start (field_bounds x).2.1
      ⟨by omega, (field_bounds y).2.1⟩

theorem dispatch_gap {x y : Raw} (finiteX : Finite x)
    (notSmaller : ¬lessMagnitude x y = true) :
    (FmodBits.wrapSubtract (effectiveExponent x) (effectiveExponent y)).toNat =
        (effectiveExponent x).toNat - (effectiveExponent y).toNat ∧
      (FmodBits.wrapSubtract (effectiveExponent x) (effectiveExponent y)).toNat ≤ 2045 := by
  apply FmodBits.finite_exponent_difference (field_bounds x).2.1 (field_bounds y).2.1
    (field_bounds x).2.2.1 (effective_finite finiteX) (field_bounds y).2.2.1
    effective_of_subnormal
  rw [← magnitude_fields, ← magnitude_fields]
  have := mt (lessMagnitude_iff x y).mpr notSmaller
  omega

/-- The actual answer bit pattern, with the literal `single x` early return.
The divisor sign is ignored; the dividend sign reaches zero and normalization. -/
def run (x y : Raw) : Raw :=
  if lessMagnitude x y then x else
    FmodBits.finish x.msb (effectiveExponent y)
      (FmodBits.reduceGap (significand y) (start x y)
        (FmodBits.wrapSubtract (effectiveExponent x) (effectiveExponent y)))

theorem run_early {x y : Raw} (smaller : magnitude x < magnitude y) : run x y = x := by
  rw [run, ite_eq_left ((lessMagnitude_iff x y).mpr smaller)]

/-- All raw-field preconditions for the bounded circuits are discharged from
finite inputs and the non-early dispatch. The right side is a bit-pattern
specification, including exact preservation of an early-return dividend. -/
theorem run_bits {x y : Raw} (finiteX : Finite x) (nonzeroY : Nonzero y) :
    run x y =
      if magnitude x < magnitude y then x else
        FmodBits.encodePacket (FmodPack.finish x.msb
          (Fmod.loop (significand y).toNat
            (Fmod.start 52 (significand y).toNat (highFirst x))
            ((effectiveExponent x).toNat - (effectiveExponent y).toNat))
          (effectiveExponent y).toNat) := by
  have positive := nonzero_significand nonzeroY
  by_cases smaller : lessMagnitude x y = true
  · rw [run, ite_eq_left smaller, ite_eq_left ((lessMagnitude_iff x y).mp smaller)]
  · have notSmaller := mt (lessMagnitude_iff x y).mpr smaller
    rw [run, ite_eq_right smaller, ite_eq_right notSmaller]
    have small :
        (FmodBits.reduceGap (significand y) (start x y)
          (FmodBits.wrapSubtract (effectiveExponent x) (effectiveExponent y))).toNat < 2 ^ 53 := by
      rw [FmodBits.reduceGap_eq_loop positive (field_bounds y).2.1 (start_bound positive)]
      exact Nat.lt_trans (Fmod.loop_lt positive (start_bound positive) _) (field_bounds y).2.1
    rw [FmodBits.finish_eq_model small (effectiveExponent y) (field_bounds y).2.2.1,
      FmodBits.reduceGap_eq_loop positive (field_bounds y).2.1 (start_bound positive),
      (dispatch_gap finiteX smaller).1, start_toNat positive]

/-- End-to-end finite binary64 specification of this fixed-width model. The
remainder is exact and finite; the dividend sign is retained even at zero. -/
theorem run_correct {x y : Raw} (finiteX : Finite x) (finiteY : Finite y)
    (nonzeroY : Nonzero y) :
    let packet := FmodBits.decodePacket (run x y)
    FmodPack.Valid packet ∧ packet.negative = x.msb ∧
      FmodPack.decodedMagnitude packet = magnitude x % magnitude y ∧
      FmodPack.decodedSigned packet =
        FmodPack.signedMagnitude x.msb (magnitude x % magnitude y) := by
  have positive := nonzero_significand nonzeroY
  have model := FmodPack.packedFiniteFmod_correct (highFirst_length x) positive
    (field_bounds y).2.1 (field_bounds x).2.2.1 (effective_finite finiteX)
    (field_bounds y).2.2.1 (effective_finite finiteY) effective_of_subnormal x.msb
  by_cases smaller : magnitude x < magnitude y
  · rw [run_early smaller]
    refine ⟨decode_valid finiteX, rfl, ?_, ?_⟩
    · change magnitude x = magnitude x % magnitude y
      rw [Nat.mod_eq_of_lt smaller]
    · change FmodPack.signedMagnitude x.msb (magnitude x) = _
      rw [Nat.mod_eq_of_lt smaller]
  · have notSmaller : ¬Fmod.readBits 0 (highFirst x) * 2 ^ (effectiveExponent x).toNat <
        (significand y).toNat * 2 ^ (effectiveExponent y).toNat := by
      simpa only [highFirst_read, ← magnitude_fields] using smaller
    simp only [FmodPack.packedFiniteFmod, ite_eq_right notSmaller] at model
    simp only [FmodPack.fractionWidth] at model
    rw [run_bits finiteX nonzeroY, ite_eq_right smaller, FmodBits.decode_encode model.1]
    simpa only [highFirst_read, ← magnitude_fields] using model

/-- Exponent zero denotes either a subnormal result or a signed zero. -/
theorem run_subnormal_iff {x y : Raw} (finiteX : Finite x) (finiteY : Finite y)
    (nonzeroY : Nonzero y) :
    (FmodBits.decodePacket (run x y)).exponent = 0 ↔
      magnitude x % magnitude y < 2 ^ 52 * 2 := by
  have correct := run_correct finiteX finiteY nonzeroY
  rw [FmodPack.subnormal_iff_small correct.1.1, correct.2.2.1]
  rfl

/-- Exact multiples produce the dividend's signed zero, including on the
zero-dividend early-return branch. Exponent zero also covers subnormal output. -/
theorem run_zero_fields {x y : Raw} (finiteX : Finite x) (finiteY : Finite y)
    (nonzeroY : Nonzero y) (multiple : magnitude x % magnitude y = 0) :
    let packet := FmodBits.decodePacket (run x y)
    packet.negative = x.msb ∧ packet.exponent = 0 ∧ packet.fraction = 0 := by
  have correct := run_correct finiteX finiteY nonzeroY
  have zeroExponent : (FmodBits.decodePacket (run x y)).exponent = 0 := by
    rw [run_subnormal_iff finiteX finiteY nonzeroY, multiple]
    decide
  refine ⟨correct.2.1, zeroExponent, ?_⟩
  have zeroMagnitude := correct.2.2.1
  rw [multiple] at zeroMagnitude
  simp only [FmodPack.decodedMagnitude, FmodPack.decodedSignificand,
    FmodPack.effectiveExponent, zeroExponent] at zeroMagnitude
  simp at zeroMagnitude
  omega

-- Non-vacuous raw-pattern witnesses: preserve negative zero on early return;
-- the least normal modulo the greatest subnormal is the least subnormal;
-- negative twice the least normal modulo the least normal is negative zero.
example : run (0x8000000000000000#64) (1#64) = 0x8000000000000000#64 := by
  apply run_early
  decide

example : magnitude (run (0x0010000000000000#64) (0x000fffffffffffff#64)) = 2 := by
  exact (run_correct (x := 0x0010000000000000#64) (y := 0x000fffffffffffff#64)
    (by unfold Finite; decide) (by unfold Finite; decide)
    (by unfold Nonzero; decide)).2.2.1.trans (by decide)

example :
    let packet := FmodBits.decodePacket (run (0x8020000000000000#64) (0x0010000000000000#64))
    packet.negative = true ∧ packet.exponent = 0 ∧ packet.fraction = 0 := by
  exact run_zero_fields (by unfold Finite; decide) (by unfold Finite; decide)
    (by unfold Nonzero; decide) (by decide)

end FmodFields

#print axioms FmodFields.fields_decode
#print axioms FmodFields.encode_decode
#print axioms FmodFields.magnitude_order
#print axioms FmodFields.lessMagnitude_iff
#print axioms FmodFields.highFirst_read
#print axioms FmodFields.start_toNat
#print axioms FmodFields.dispatch_gap
#print axioms FmodFields.run_early
#print axioms FmodFields.run_bits
#print axioms FmodFields.run_correct
#print axioms FmodFields.run_subnormal_iff
#print axioms FmodFields.run_zero_fields
