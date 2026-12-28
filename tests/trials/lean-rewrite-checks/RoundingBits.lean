import FloatStepLists
import Rounding

/-!
The low-first bit decisions in the finite rounding trial. The raw
exponent is biased by 1023. For magnitudes from one up to 2^52,
split the significand into discarded bits and retained integer bits,
including the implicit one. The most significant discarded bit is the
guard; all lower bits contribute to sticky.
-/

namespace RoundingBits

open FloatPredicates.Constructive (value value_lt value_append value_take_drop fold_or_value)
open FloatStepLists (inc inc_mod inc_length)

def shift (exp : List Bool) := min 52 (value (inc (exp.take 10)))

theorem shift_correct (exp : List Bool) (width : exp.length = 11)
    (lo : 1023 ≤ value exp) (hi : value exp < 2047) :
    shift exp = min 52 (value exp - 1023) := by
  have split := value_take_drop exp 10 (by omega)
  have bound := value_lt (exp.take 10)
  have len : (exp.take 10).length = 10 := by simp [width]
  rw [len] at bound
  rw [shift, inc_mod, len]
  apply congrArg (min 52)
  omega

def discarded (low : List Bool) (g : Bool) := value (low ++ [g])
def scale (low : List Bool) := 2 ^ (low.length + 1)
def integerPart (kept : List Bool) := value (kept ++ [true])

theorem significand_split (low : List Bool) (g : Bool) (kept : List Bool) :
    value (low ++ [g] ++ kept ++ [true]) =
      integerPart kept * scale low + discarded low g := by
  rw [List.append_assoc (low ++ [g]), value_append (low ++ [g])]
  simp only [List.length_append, List.length_singleton, integerPart, scale, discarded]
  rw [Nat.mul_comm, Nat.add_comm]

theorem remainder_bound (low : List Bool) (g : Bool) :
    discarded low g < scale low := by
  simpa [discarded, scale] using value_lt (low ++ [g])

theorem discarded_bits (low : List Bool) (g : Bool) :
    (g = decide (scale low ≤ 2 * discarded low g)) ∧
    (low.foldr Bool.or false =
      decide (discarded low g ≠ 0 ∧ 2 * discarded low g ≠ scale low)) := by
  have bound := value_lt low
  rw [fold_or_value]
  cases g <;> simp [discarded, value_append, value, scale, Nat.pow_succ] <;> omega

-- If all fraction bits are discarded, the low exponent bit serves
-- as the implicit one. Otherwise the next fraction bit decides parity.
theorem parity (kept exp tail : List Bool)
    (bias : kept = [] → value exp = 1023) :
    (kept ++ exp ++ tail).head? = some (decide (integerPart kept % 2 = 1)) := by
  cases kept with
  | nil =>
    specialize bias rfl
    cases exp with
    | nil => simp [value] at bias
    | cons b bs =>
      cases b <;> simp [integerPart, value] at * <;> omega
  | cons b bs =>
    cases b <;> simp [integerPart, value] <;> omega

-- Clearing the discarded prefix and optionally incrementing the rest
-- realizes the encoded update. The premise rules out wrap of the high part.
def rebuild (width : Nat) (high : List Bool) (up : Bool) : List Bool :=
  List.replicate width false ++ (if up then inc high else high)

theorem rebuild_value (width : Nat) (high : List Bool) (up : Bool)
    (room : value high + up.toNat < 2 ^ high.length) :
    value (rebuild width high up) = 2 ^ width * (value high + up.toNat) := by
  rw [rebuild, value_append, FloatPredicates.Constructive.value_replicate_false]
  cases up <;> simp [inc_mod] at room ⊢
  rw [Nat.mod_eq_of_lt room]

-- A finite input in the split branch has exponent 1023..1074.
-- Even if all retained fraction bits are ones, carrying into the
-- exponent cannot reach the sign or wrap the word.
theorem high_room (kept exp : List Bool) (s up : Bool)
    (width : exp.length = 11) (hi : value exp < 1075) :
    value (kept ++ exp ++ [s]) + up.toNat < 2 ^ (kept ++ exp ++ [s]).length := by
  have bound := value_lt kept
  have top : value (exp ++ [s]) ≤ 3122 := by
    rw [value_append, width]
    cases s <;> simp [value] <;> omega
  have prod := Nat.mul_le_mul_left (2 ^ kept.length) top
  rw [List.append_assoc, value_append, List.length_append, List.length_append,
    width, List.length_singleton, Nat.pow_add]
  cases up <;> simp <;> omega

-- The exponent contribution increases by one binade exactly at a carry.
-- Otherwise the fraction is the updated integer minus its leading one,
-- shifted back by the number of discarded bits.
def encoded (s : Bool) (e k n : Nat) :=
  let sign := 2048 * s.toNat
  if n = 2^(k+1) then (sign + e + 1) * 2^52
  else (sign + e) * 2^52 + (n - 2^k) * 2^(52-k)

theorem encoded_update (kept exp : List Bool) (s up : Bool)
    (width : exp.length = 11) (hi : value exp < 1075) (fit : kept.length ≤ 52) :
    value (rebuild (52-kept.length) (kept ++ exp ++ [s]) up) =
      encoded s (value exp) kept.length (integerPart kept + up.toNat) := by
  have powers : 2^(52-kept.length) * 2^kept.length = (2 : Nat)^52 := by
    rw [← Nat.pow_add, Nat.sub_add_cancel fit]
  have high : value (kept ++ exp ++ [s]) + up.toNat =
      2^kept.length * (2048*s.toNat + value exp) + (value kept + up.toNat) := by
    rw [List.append_assoc, value_append, value_append, width]
    simp [value, Nat.add_assoc, Nat.add_comm]
  rw [rebuild_value _ _ _ (high_room kept exp s up width hi), high, Nat.mul_add,
    ← Nat.mul_assoc, powers, Nat.mul_comm (2^52)]
  simp only [encoded, integerPart, value_append, value, Bool.toNat_true,
    Nat.mul_zero, Nat.add_zero, Nat.mul_one]
  split
  · rename_i carry
    rw [Nat.pow_succ] at carry
    rw [show value kept + up.toNat = 2^kept.length by omega, powers]
    omega
  · rw [show value kept + 2^kept.length + up.toNat - 2^kept.length =
      value kept + up.toNat by omega, Nat.mul_comm (2^(52-kept.length))]

-- Below one, raw magnitude order suffices for both flags. Express
-- the magnitude as r/d, with the same denominator on each binade.
-- Subnormals omit the leading one and use the minimum normal scale.
def smallNumerator (e f : Nat) := if e = 0 then f else 2^52 + f
def smallDenominator (e : Nat) := 2 ^ (1075 - max 1 e)

theorem small_bits (e f : Nat) (below : e < 1023) (fraction : f < 2^52) :
    let m := e * 2^52 + f
    let half := 1022 * 2^52
    let r := smallNumerator e f
    let d := smallDenominator e
    r < d ∧ (half ≤ m ↔ d ≤ 2*r) ∧
      ((m ≠ 0 ∧ m ≠ half) ↔ (r ≠ 0 ∧ 2*r ≠ d)) := by
  dsimp only [smallNumerator, smallDenominator]
  by_cases h : e = 1022
  · subst e
    simp only [show max 1 1022 = 1022 by decide, show 1075 - 1022 = 53 by decide,
      ite_eq_right (by decide : (1022 : Nat) ≠ 0)]
    omega
  · have bound : 2^54 ≤ (2 : Nat)^(1075 - max 1 e) :=
      Nat.pow_le_pow_right (by decide) (by omega)
    split <;> omega

-- These decisions feed the same four policies as the arithmetic proof.
-- They specify the selected signed integer before encoding the result.
open Rounding (Policy rounded SignedInteger)

def splitDecision (policy : Policy) (negative : Bool)
    (low : List Bool) (g : Bool) (kept exp tail : List Bool) : SignedInteger :=
  let odd := (kept ++ exp ++ tail).headD false
  let up := policy negative g (low.foldr Bool.or false) odd
  ⟨negative, integerPart kept + up.toNat⟩

theorem split_correct (policy : Policy) (negative : Bool)
    (low : List Bool) (g : Bool) (kept exp tail : List Bool)
    (size : kept.length + 1023 = value exp) :
    splitDecision policy negative low g kept exp tail =
      rounded policy negative (integerPart kept) (discarded low g) (scale low) := by
  have f := discarded_bits low g
  have p := parity kept exp tail (by intro h; simp [h] at size; exact size.symm)
  simp only [splitDecision, rounded, List.headD_eq_head?_getD, p, Option.getD_some,
    Rounding.guard, Rounding.sticky, Rounding.odd, ← f.1, ← f.2]

def smallDecision (policy : Policy) (negative : Bool) (m : Nat) : SignedInteger :=
  let half := 1022 * 2^52
  let up := policy negative (decide (half ≤ m)) (decide (m ≠ 0 ∧ m ≠ half)) false
  ⟨negative, up.toNat⟩

theorem small_correct (policy : Policy) (negative : Bool) (e f : Nat)
    (below : e < 1023) (fraction : f < 2^52) :
    smallDecision policy negative (e * 2^52 + f) =
      rounded policy negative 0 (smallNumerator e f) (smallDenominator e) := by
  have h := small_bits e f below fraction
  simp only [smallDecision, rounded, Rounding.guard, Rounding.sticky,
    h.2.1, h.2.2, Nat.zero_add]
  rfl

#print axioms split_correct
#print axioms small_correct
#print axioms shift_correct
#print axioms significand_split
#print axioms discarded_bits
#print axioms parity
#print axioms rebuild_value
#print axioms high_room
#print axioms encoded_update
#print axioms small_bits
end RoundingBits
