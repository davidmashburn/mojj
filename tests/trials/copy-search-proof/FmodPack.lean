import Fmod

/-!
Arithmetic model of the last `normalize` / `packRemainder` operations in the
finite S/K remainder trial. Magnitudes use the same integer unit as `Fmod`:
the common binary64 factor 2^(-1075) is omitted. A normal significand has its
hidden bit at position 52; exponent zero means no hidden bit and effective
exponent one. The sign bit is retained separately, including for zero.

This proves exact representability and the decoded arithmetic result. It does
not prove S/K reduction, bit-list encoding, fixed-width operations, or the
correspondence between this arithmetic model and an actual Float64 bitcast.
-/
namespace FmodPack

def fractionWidth : Nat := 52
def hiddenBit : Nat := 2 ^ fractionWidth
def significandLimit : Nat := 2 ^ (fractionWidth + 1)
def largestFiniteExponent : Nat := 2046

/-- The counter is still the effective exponent, before zero is substituted
for a subnormal exponent field. `shifts` counts only normalization shifts. -/
structure State where
  significand : Nat
  counter : Nat
  shifts : Nat
  deriving DecidableEq, Repr

/-- `extra` is the input effective exponent minus one. This is the arithmetic
form of checking bit 52, then shifting while the exponent exceeds one. -/
def normalize (remainder : Nat) : Nat → State
  | 0 => ⟨remainder, 1, 0⟩
  | extra + 1 =>
      if hiddenBit ≤ remainder then ⟨remainder, extra + 2, 0⟩
      else
        let next := normalize (2 * remainder) extra
        { next with shifts := next.shifts + 1 }

/-- The arithmetic invariant at the stopping state; it also excludes losing a
high bit when the implementation keeps its 55-bit working width. -/
theorem normalize_invariant {remainder : Nat}
    (bound : remainder < significandLimit) (extra : Nat) :
    let result := normalize remainder extra
    result.significand < significandLimit ∧
    result.significand = remainder * 2 ^ result.shifts ∧
    1 ≤ result.counter ∧ result.counter + result.shifts = extra + 1 ∧
    (hiddenBit ≤ result.significand ∨ result.counter = 1) := by
  induction extra generalizing remainder with
  | zero =>
      dsimp only [normalize]
      exact ⟨bound, by simp, by omega, by omega, Or.inr rfl⟩
  | succ extra ih =>
      rw [normalize]
      split
      · dsimp only
        exact ⟨bound, by simp, by omega, by omega, Or.inl ‹hiddenBit ≤ remainder›⟩
      · dsimp only
        have nextBound : 2 * remainder < significandLimit := by
          unfold hiddenBit fractionWidth at *
          unfold significandLimit fractionWidth
          omega
        obtain ⟨size, scale, positive, counter, stopped⟩ := ih nextBound
        refine ⟨size, ?_, positive, by omega, stopped⟩
        rw [scale]
        simp only [Nat.pow_succ, Nat.mul_comm, Nat.mul_assoc]

/-- Any nonzero remainder reaches bit 52 after at most 52 left shifts. -/
theorem normalize_shifts_le {remainder : Nat} (positive : 0 < remainder)
    (bound : remainder < significandLimit) (extra : Nat) :
    (normalize remainder extra).shifts ≤ fractionWidth := by
  obtain ⟨size, scale, _, _, _⟩ := normalize_invariant bound extra
  have lower : 2 ^ (normalize remainder extra).shifts ≤
      remainder * 2 ^ (normalize remainder extra).shifts := by
    simpa only [Nat.one_mul] using Nat.mul_le_mul_right
      (2 ^ (normalize remainder extra).shifts) positive
  rw [← scale] at lower
  have powers : 2 ^ (normalize remainder extra).shifts <
      2 ^ (fractionWidth + 1) := Nat.lt_of_le_of_lt lower size
  have := (Nat.pow_lt_pow_iff_right (by decide : 1 < 2)).mp powers
  omega

structure Packet where
  negative : Bool
  exponent : Nat
  fraction : Nat
  deriving DecidableEq, Repr

/-- Taking the low 52 bits is reduction modulo the hidden-bit place value. -/
def pack (negative : Bool) (state : State) : Packet :=
  ⟨negative, if hiddenBit ≤ state.significand then state.counter else 0,
    state.significand % hiddenBit⟩

def effectiveExponent (packet : Packet) : Nat :=
  if packet.exponent = 0 then 1 else packet.exponent

def decodedSignificand (packet : Packet) : Nat :=
  packet.fraction + if packet.exponent = 0 then 0 else hiddenBit

def decodedMagnitude (packet : Packet) : Nat :=
  decodedSignificand packet * 2 ^ effectiveExponent packet

def signedMagnitude (negative : Bool) (magnitude : Nat) : Int :=
  if negative then -(magnitude : Int) else (magnitude : Int)

def decodedSigned (packet : Packet) : Int :=
  signedMagnitude packet.negative (decodedMagnitude packet)

def Valid (packet : Packet) : Prop :=
  packet.fraction < hiddenBit ∧ packet.exponent ≤ largestFiniteExponent

theorem pack_fraction_bound (negative : Bool) (state : State) :
    (pack negative state).fraction < hiddenBit :=
  Nat.mod_lt _ (by decide)

/-- At a stopped state the dropped hidden bit is restored by normal decoding;
at exponent one, the below-hidden-bit case instead encodes a subnormal. -/
theorem pack_exact {state : State} (bound : state.significand < significandLimit)
    (positive : 1 ≤ state.counter)
    (stopped : hiddenBit ≤ state.significand ∨ state.counter = 1)
    (negative : Bool) :
    decodedMagnitude (pack negative state) = state.significand * 2 ^ state.counter := by
  by_cases normal : hiddenBit ≤ state.significand
  · have fraction : state.significand % hiddenBit = state.significand - hiddenBit := by
      rw [Nat.mod_eq_sub_mod normal, Nat.mod_eq_of_lt]
      unfold hiddenBit significandLimit fractionWidth at *
      omega
    have nonzero : state.counter ≠ 0 := by omega
    simp only [decodedMagnitude, decodedSignificand, effectiveExponent, pack,
      ite_eq_left normal, ite_eq_right nonzero, fraction]
    congr 1
    omega
  · have small : state.significand < hiddenBit := by omega
    have counter : state.counter = 1 := stopped.resolve_left normal
    simp [decodedMagnitude, decodedSignificand, effectiveExponent, pack,
      normal, Nat.mod_eq_of_lt small, counter]

/-- The trial handles zero before normalization, preserving the dividend sign. -/
def finish (negative : Bool) (remainder exponent : Nat) : Packet :=
  if remainder = 0 then ⟨negative, 0, 0⟩
  else pack negative (normalize remainder (exponent - 1))

def normalizationShifts (remainder exponent : Nat) : Nat :=
  if remainder = 0 then 0 else (normalize remainder (exponent - 1)).shifts

theorem finish_sign (negative : Bool) (remainder exponent : Nat) :
    (finish negative remainder exponent).negative = negative := by
  unfold finish
  split <;> rfl

theorem finish_zero (negative : Bool) (exponent : Nat) :
    finish negative 0 exponent = ⟨negative, 0, 0⟩ := by
  simp [finish]

theorem finish_exact {remainder exponent : Nat} (bound : remainder < significandLimit)
    (effective : 1 ≤ exponent) (negative : Bool) :
    decodedMagnitude (finish negative remainder exponent) = remainder * 2 ^ exponent := by
  by_cases zero : remainder = 0
  · simp [zero, finish_zero, decodedMagnitude, decodedSignificand, effectiveExponent]
  · rw [finish, ite_eq_right zero]
    obtain ⟨size, scale, positive, counter, stopped⟩ := normalize_invariant bound (exponent - 1)
    rw [pack_exact size positive stopped, scale, Nat.mul_assoc, ← Nat.pow_add,
      Nat.add_comm (normalize remainder (exponent - 1)).shifts, counter,
      Nat.sub_add_cancel effective]

theorem finish_valid {remainder exponent : Nat} (bound : remainder < significandLimit)
    (finite : exponent ≤ largestFiniteExponent) (negative : Bool) :
    Valid (finish negative remainder exponent) := by
  unfold finish Valid
  split
  · change 0 < hiddenBit ∧ 0 ≤ largestFiniteExponent
    exact ⟨by decide, by decide⟩
  · obtain ⟨_, _, _, counter, _⟩ := normalize_invariant bound (exponent - 1)
    refine ⟨pack_fraction_bound _ _, ?_⟩
    dsimp only [pack]
    split <;> unfold largestFiniteExponent at * <;> omega

theorem finish_shifts_le {remainder exponent : Nat} (bound : remainder < significandLimit) :
    normalizationShifts remainder exponent ≤ fractionWidth := by
  unfold normalizationShifts
  split
  · exact Nat.zero_le _
  · exact normalize_shifts_le (by omega) bound _

theorem finish_signed_exact {remainder exponent : Nat} (bound : remainder < significandLimit)
    (effective : 1 ≤ exponent) (negative : Bool) :
    decodedSigned (finish negative remainder exponent) =
      signedMagnitude negative (remainder * 2 ^ exponent) := by
  unfold decodedSigned
  rw [finish_sign, finish_exact bound effective]

/-- Exponent zero is chosen precisely below bit 52; on a stopped state that
case has counter one, so neither a right shift nor rounding is needed. -/
theorem pack_subnormal {state : State} (positive : 1 ≤ state.counter)
    (stopped : hiddenBit ≤ state.significand ∨ state.counter = 1)
    (negative : Bool) :
    (pack negative state).exponent = 0 ↔
      state.significand < hiddenBit ∧ state.counter = 1 := by
  unfold pack
  dsimp only
  split <;> omega

/-- For valid fraction fields, exponent zero is equivalent to a magnitude
strictly below the least normal binary64 magnitude in the common unit. -/
theorem subnormal_iff_small {packet : Packet} (fraction : packet.fraction < hiddenBit) :
    packet.exponent = 0 ↔ decodedMagnitude packet < hiddenBit * 2 := by
  by_cases zero : packet.exponent = 0
  · simp [zero, decodedMagnitude, decodedSignificand, effectiveExponent]
    omega
  · have one : 1 ≤ packet.exponent := by omega
    have power : 2 ≤ 2 ^ packet.exponent := by
      exact Nat.pow_le_pow_right (by decide : 0 < 2) one
    have magnitude : hiddenBit * 2 ≤ decodedMagnitude packet := by
      simp only [decodedMagnitude, decodedSignificand, effectiveExponent, ite_eq_right zero]
      exact Nat.mul_le_mul (by omega) power
    omega

theorem finish_subnormal_iff {remainder exponent : Nat}
    (bound : remainder < significandLimit) (effective : 1 ≤ exponent)
    (finite : exponent ≤ largestFiniteExponent) (negative : Bool) :
    (finish negative remainder exponent).exponent = 0 ↔
      remainder * 2 ^ exponent < hiddenBit * 2 := by
  rw [subnormal_iff_small (finish_valid bound finite negative).1,
    finish_exact bound effective]

/-- Every mathematical
remainder below a binary64 divisor significand has an exact finite encoding
at each effective exponent 1..2046, with at most 52 normalization shifts. -/
theorem conditional_exact_representability {remainder divisor exponent : Nat}
    (divisorBound : divisor < significandLimit) (remainderBound : remainder < divisor)
    (effective : 1 ≤ exponent) (finite : exponent ≤ largestFiniteExponent)
    (negative : Bool) :
    Valid (finish negative remainder exponent) ∧
    (finish negative remainder exponent).negative = negative ∧
    decodedMagnitude (finish negative remainder exponent) = remainder * 2 ^ exponent ∧
    decodedSigned (finish negative remainder exponent) =
      signedMagnitude negative (remainder * 2 ^ exponent) ∧
    normalizationShifts remainder exponent ≤ fractionWidth := by
  have bound := Nat.lt_trans remainderBound divisorBound
  exact ⟨finish_valid bound finite negative, finish_sign _ _ _, finish_exact bound effective _,
    finish_signed_exact bound effective _, finish_shifts_le bound⟩

private theorem readBits_bound (accumulator : Nat) (bits : List Bool) :
    Fmod.readBits accumulator bits < (accumulator + 1) * 2 ^ bits.length := by
  induction bits generalizing accumulator with
  | nil => simp only [Fmod.readBits, List.length_nil, Nat.pow_zero, Nat.mul_one]; omega
  | cons bit rest ih =>
      have bitBound := bit.toNat_le
      calc
        Fmod.readBits accumulator (bit :: rest) <
            (2 * accumulator + bit.toNat + 1) * 2 ^ rest.length := ih _
        _ ≤ ((accumulator + 1) * 2) * 2 ^ rest.length :=
          Nat.mul_le_mul_right _ (by omega)
        _ = (accumulator + 1) * 2 ^ (bit :: rest).length := by
          simp only [List.length_cons, Nat.pow_succ, Nat.mul_comm, Nat.mul_assoc]

theorem dividend_bound {bits : List Bool} (length : bits.length = fractionWidth + 1) :
    Fmod.readBits 0 bits < significandLimit := by
  simpa only [length, Nat.zero_add, Nat.one_mul, significandLimit] using readBits_bound 0 bits

theorem finite_remainder_bound {bits : List Bool} {divisor : Nat}
    (length : bits.length = fractionWidth + 1) (positive : 0 < divisor)
    (divisorBound : divisor < significandLimit) (gap : Nat) :
    Fmod.loop divisor (Fmod.start fractionWidth divisor bits) gap < divisor := by
  apply Fmod.loop_lt positive
  unfold Fmod.start
  split
  · have initial := Fmod.prefix_lt positive bits
    omega
  · exact Fmod.normalized_start (dividend_bound length) ⟨by omega, divisorBound⟩

/-- The early-return magnitude is repacked in this arithmetic model. For
canonical binary64 input it is the same magnitude and sign; bitwise identity
of that early return is not asserted by this model. -/
def packedFiniteFmod (negative : Bool) (bits : List Bool) (divisor ex ey : Nat) : Packet :=
  if Fmod.readBits 0 bits * 2 ^ ex < divisor * 2 ^ ey then
    finish negative (Fmod.readBits 0 bits) ex
  else finish negative (Fmod.loop divisor (Fmod.start fractionWidth divisor bits) (ex - ey)) ey

/-- Connects both finite recurrence branches to exact normal/subnormal packing
and the mathematical modulus. The sign is the dividend's, including zero. -/
theorem packedFiniteFmod_correct {bits : List Bool} {divisor ex ey : Nat}
    (length : bits.length = fractionWidth + 1) (positive : 0 < divisor)
    (divisorBound : divisor < significandLimit)
    (effectiveX : 1 ≤ ex) (finiteX : ex ≤ largestFiniteExponent)
    (effectiveY : 1 ≤ ey) (finiteY : ey ≤ largestFiniteExponent)
    (subnormalY : divisor < hiddenBit → ey = 1) (negative : Bool) :
    Valid (packedFiniteFmod negative bits divisor ex ey) ∧
    (packedFiniteFmod negative bits divisor ex ey).negative = negative ∧
    decodedMagnitude (packedFiniteFmod negative bits divisor ex ey) =
      (Fmod.readBits 0 bits * 2 ^ ex) % (divisor * 2 ^ ey) ∧
    decodedSigned (packedFiniteFmod negative bits divisor ex ey) =
      signedMagnitude negative ((Fmod.readBits 0 bits * 2 ^ ex) % (divisor * 2 ^ ey)) := by
  have arithmetic := Fmod.finiteFmod_eq_mod bits length positive divisorBound effectiveX subnormalY
  have validity : Valid (packedFiniteFmod negative bits divisor ex ey) := by
    unfold packedFiniteFmod
    split
    · exact finish_valid (dividend_bound length) finiteX _
    · exact finish_valid
        (Nat.lt_trans (finite_remainder_bound length positive divisorBound _) divisorBound) finiteY _
  have sign : (packedFiniteFmod negative bits divisor ex ey).negative = negative := by
    unfold packedFiniteFmod
    split <;> exact finish_sign _ _ _
  have magnitude : decodedMagnitude (packedFiniteFmod negative bits divisor ex ey) =
      Fmod.finiteFmod fractionWidth bits divisor ex ey := by
    by_cases smaller : Fmod.readBits 0 bits * 2 ^ ex < divisor * 2 ^ ey
    · simpa only [packedFiniteFmod, Fmod.finiteFmod, ite_eq_left smaller] using
        finish_exact (dividend_bound length) effectiveX negative
    · simpa only [packedFiniteFmod, Fmod.finiteFmod, ite_eq_right smaller] using
        finish_exact
          (Nat.lt_trans (finite_remainder_bound length positive divisorBound (ex - ey)) divisorBound)
          effectiveY negative
  rw [arithmetic] at magnitude
  refine ⟨validity, sign, magnitude, ?_⟩
  unfold decodedSigned
  rw [sign, magnitude]

-- The smallest positive subnormal, a negative exact zero, the normal boundary,
-- and a witness showing that the uniform 52-shift limit is attained.
example : finish false 1 1 = ⟨false, 0, 1⟩ := by decide
example : finish true 0 2046 = ⟨true, 0, 0⟩ := by decide
example : finish false hiddenBit 1 = ⟨false, 1, 0⟩ := by decide
example : finish true 1 53 = ⟨true, 1, 0⟩ := by decide
example : normalizationShifts 1 53 = 52 := by decide

end FmodPack

#print axioms FmodPack.normalize_invariant
#print axioms FmodPack.normalize_shifts_le
#print axioms FmodPack.pack_fraction_bound
#print axioms FmodPack.pack_exact
#print axioms FmodPack.finish_sign
#print axioms FmodPack.finish_zero
#print axioms FmodPack.finish_exact
#print axioms FmodPack.finish_valid
#print axioms FmodPack.finish_shifts_le
#print axioms FmodPack.finish_signed_exact
#print axioms FmodPack.pack_subnormal
#print axioms FmodPack.subnormal_iff_small
#print axioms FmodPack.finish_subnormal_iff
#print axioms FmodPack.conditional_exact_representability
#print axioms FmodPack.dividend_bound
#print axioms FmodPack.finite_remainder_bound
#print axioms FmodPack.packedFiniteFmod_correct
