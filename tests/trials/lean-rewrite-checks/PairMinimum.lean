import Init

/-!
A standalone binary64 value model for `tests/trials/primitive-basis/pair-min.mojj`:

  broadcastLeft is numpy.copysign numpy.copysign left
  pairMin is (numpy.min of append) rank 0
  minimumByPairs is broadcastLeft pairMin (broadcastLeft reflex)

The bit operations and native minimum branch order reproduce Extrema.lean.
`copySign` assumes the external C copysign returns the first argument's 63
nonsign bits unchanged and the second argument's sign bit, including signaling
NaNs. `numericMinimum` specifies LLVM minimum on non-NaNs (negative zero wins).
The latter operation is used only after the source lane's explicit NaN check.
These are semantic models, not proofs about C, LLVM, compiled Mojo, or hardware.

Each scalar append is assumed to form the ordered two-element Float64 lane
[left, right]. The function-indexed lifting assumes earlier NumPy broadcasts
have aligned the original operands at each common output index. It does not
prove shape validation, broadcasting indices, rank dispatch, dtype rejection,
allocation, memory safety, evaluation order, or floating-point status flags.
All 2^64 encodings are admitted; no finite-only or no-NaN hypothesis is needed
for the final per-pair equality.
-/
namespace PairMinimum

abbrev Bits := BitVec 64

def signMask : Bits := 0x8000000000000000
def magnitudeMask : Bits := 0x7fffffffffffffff
def quietMask : Bits := 0x0008000000000000
def positiveInfinity : Bits := 0x7ff0000000000000

def sign (a : Bits) : Bool := a.msb
def magnitude (a : Bits) : Bits := a &&& magnitudeMask
def nan (a : Bits) : Bool := decide (magnitude a > positiveInfinity)
def quiet (a : Bits) : Bits := a ||| quietMask

def less (a b : Bits) : Bool :=
  if magnitude a == 0 && magnitude b == 0 then false
  else if sign a != sign b then sign a
  else if sign a then decide (magnitude b < magnitude a)
  else decide (magnitude a < magnitude b)

-- Native `_minimum_float64`, including its independently checked NaN guards.
def minimumBits (a b : Bits) : Bits :=
  if nan a then quiet a
  else if nan b then quiet b
  else if less a b then a
  else if less b a then b
  else if sign b then b else a

-- Non-NaN LLVM minimum value semantics; equal negative operands are identical,
-- while the sign-based tie branch selects negative zero from a mixed-zero pair.
def numericMinimum (a b : Bits) : Bits :=
  if less a b then a
  else if less b a then b
  else if sign b then b else a

-- Source `_Extremum[True].lane` prechecks each input for NaN, then steps.
def scan (result : Bits) : List Bits → Bits
  | [] => result
  | value :: rest =>
    if nan value then quiet value
    else scan (numericMinimum result value) rest

-- Empty rejection and singleton preservation match the reduction wrapper/lane.
def minimumReduction : List Bits → Option Bits
  | [] => none
  | [value] => some value
  | first :: second :: rest => some (scan positiveInfinity (first :: second :: rest))

def copySign (a b : Bits) : Bits :=
  (a &&& magnitudeMask) ||| (b &&& signMask)

def broadcastLeft (a b : Bits) : Bits := copySign (copySign a b) a
def broadcastRight (a b : Bits) : Bits := broadcastLeft b a

def pairMin (a b : Bits) : Option Bits := minimumReduction [a, b]
def minimumByPairs (a b : Bits) : Option Bits :=
  pairMin (broadcastLeft a b) (broadcastRight a b)

-- This equality preserves the complete original encoding, not only its value.
theorem restore_left_bits (a b : Bits) : broadcastLeft a b = a := by
  change (((a &&& ~~~signMask) ||| (b &&& signMask)) &&& ~~~signMask) |||
    (a &&& signMask) = a
  ext i h
  simp only [BitVec.getElem_and, BitVec.getElem_or, BitVec.getElem_not]
  cases a[i] <;> cases b[i] <;> cases signMask[i] <;> decide

theorem restore_right_bits (a b : Bits) : broadcastRight a b = b :=
  restore_left_bits b a

private theorem magnitude_nat (a : Bits) :
    (magnitude a).toNat = a.toNat % 9223372036854775808 := by
  change a.toNat &&& (2^63 - 1) = a.toNat % 2^63
  exact Nat.and_two_pow_sub_one_eq_mod _ _

private theorem magnitude_of_nonnegative (a : Bits) (hs : sign a = false) :
    magnitude a = a := by
  apply BitVec.eq_of_toNat_eq
  rw [magnitude_nat]
  have hb := BitVec.msb_eq_false_iff_two_mul_lt.mp hs
  change 2 * a.toNat < 18446744073709551616 at hb
  omega

private theorem clear_magnitude_bound (a : Bits) (hn : nan a = false) :
    (magnitude a).toNat ≤ 9218868437227405312 := by
  have h := of_decide_eq_false hn
  change ¬9218868437227405312 < (magnitude a).toNat at h
  omega

private theorem sign_infinity : sign positiveInfinity = false := by decide
private theorem magnitude_infinity : magnitude positiveInfinity = positiveInfinity := by decide
private theorem infinity_ne_zero : positiveInfinity ≠ (0 : Bits) := by decide

-- The seeded reduction's first numeric step is an exact identity, even at -0.
theorem positive_infinity_seed (a : Bits) (hn : nan a = false) :
    numericMinimum positiveInfinity a = a := by
  have hb := clear_magnitude_bound a hn
  cases hs : sign a with
  | true =>
    simp [numericMinimum, less, magnitude_infinity, sign_infinity, hs]
  | false =>
    have hm := magnitude_of_nonnegative a hs
    have hnot : ¬positiveInfinity < magnitude a := by
      change ¬9218868437227405312 < (magnitude a).toNat
      omega
    by_cases hl : magnitude a < positiveInfinity
    · simp [numericMinimum, less, magnitude_infinity, sign_infinity,
        hs, hnot, hl]
      intro _ impossible
      exact False.elim (infinity_ne_zero impossible)
    · have heq : magnitude a = positiveInfinity := by
        apply BitVec.eq_of_toNat_eq
        change (magnitude a).toNat = 9218868437227405312
        change ¬(magnitude a).toNat < 9218868437227405312 at hl
        omega
      have ha : a = positiveInfinity := hm.symm.trans heq
      subst a
      simp [numericMinimum, less, sign_infinity]

-- No extra NaN behavior is assumed for the numeric intrinsic.
theorem numeric_step_matches_dyad (a b : Bits)
    (ha : nan a = false) (hb : nan b = false) :
    numericMinimum a b = minimumBits a b := by
  simp [minimumBits, numericMinimum, ha, hb]

-- This is the main seed/scan obligation; neither side assumes a finite input.
theorem ordered_pair_reduction (a b : Bits) :
    pairMin a b = some (minimumBits a b) := by
  cases ha : nan a with
  | true => simp [pairMin, minimumReduction, scan, minimumBits, ha]
  | false =>
    cases hb : nan b with
    | true => simp [pairMin, minimumReduction, scan, minimumBits, ha, hb]
    | false =>
      simp only [pairMin, minimumReduction, scan, ha, hb, Bool.false_eq_true,
        ↓reduceIte, positive_infinity_seed a ha]
      rw [numeric_step_matches_dyad a b ha hb]

-- Pair append followed by rank-0 min implements the dyadic minimum bit for bit.
theorem minimum_by_pairs (a b : Bits) :
    minimumByPairs a b = some (minimumBits a b) := by
  simp only [minimumByPairs, restore_left_bits, restore_right_bits,
    ordered_pair_reduction]

-- Quieting changes no other bit and sets the one quiet-bit position.
theorem quiet_changes_only_quiet_bit (a : Bits) :
    quiet a &&& ~~~quietMask = a &&& ~~~quietMask ∧
    quiet a &&& quietMask = quietMask := by
  constructor <;> ext i h <;>
    simp only [quiet, BitVec.getElem_and, BitVec.getElem_or, BitVec.getElem_not] <;>
    cases a[i] <;> cases quietMask[i] <;> decide

theorem quiet_preserves_sign (a : Bits) : sign (quiet a) = sign a := by
  have hq : quietMask.msb = false := by decide
  simp only [sign, quiet, BitVec.msb_or, hq, Bool.or_false]

-- Left-first NaN precedence retains sign and payload, setting only quietMask.
theorem first_nan_left (a b : Bits) (ha : nan a = true) :
    minimumByPairs a b = some (quiet a) := by
  rw [minimum_by_pairs]
  simp [minimumBits, ha]

theorem first_nan_right (a b : Bits)
    (ha : nan a = false) (hb : nan b = true) :
    minimumByPairs a b = some (quiet b) := by
  rw [minimum_by_pairs]
  simp [minimumBits, ha, hb]

-- Numeric ties use the source's right-sign branch; no generic equality test
-- loses the sign difference between positive zero and negative zero.
theorem numeric_tie (a b : Bits)
    (ha : nan a = false) (hb : nan b = false)
    (hab : less a b = false) (hba : less b a = false) :
    minimumByPairs a b = some (if sign b then b else a) := by
  rw [minimum_by_pairs]
  simp [minimumBits, ha, hb, hab, hba]

theorem signed_zero_pairs :
    minimumByPairs 0x0000000000000000 0x8000000000000000 =
      some 0x8000000000000000 ∧
    minimumByPairs 0x8000000000000000 0x0000000000000000 =
      some 0x8000000000000000 ∧
    minimumByPairs 0x0000000000000000 0x0000000000000000 =
      some 0x0000000000000000 ∧
    minimumByPairs 0x8000000000000000 0x8000000000000000 =
      some 0x8000000000000000 := by
  decide

-- Exact examples also make NaN payload/sign quieting and infinities observable.
theorem boundary_examples :
    minimumByPairs 0xfff00000000000ab 0x7ff00000000000cd =
      some 0xfff80000000000ab ∧
    minimumByPairs 0x3ff0000000000000 0xfff00000000000cd =
      some 0xfff80000000000cd ∧
    minimumByPairs 0x7ff80000000000ab 0xfff80000000000cd =
      some 0x7ff80000000000ab ∧
    minimumByPairs positiveInfinity 0xfff0000000000000 =
      some 0xfff0000000000000 ∧
    minimumByPairs positiveInfinity positiveInfinity = some positiveInfinity ∧
    minimumByPairs 0x0000000000000001 0x8000000000000001 =
      some 0x8000000000000001 ∧
    minimumByPairs 0xc008000000000000 0xc008000000000000 =
      some 0xc008000000000000 := by
  decide

-- Any common output index type includes empty outputs, without evaluating a
-- reduction lane there. The broadcasting/shape proof must supply these arrays.
theorem common_index_values {I : Type} (left right : I → Bits) :
    (fun i => minimumByPairs (left i) (right i)) =
      (fun i => some (minimumBits (left i) (right i))) := by
  funext i
  exact minimum_by_pairs (left i) (right i)

end PairMinimum

#print axioms PairMinimum.restore_left_bits
#print axioms PairMinimum.restore_right_bits
#print axioms PairMinimum.magnitude_nat
#print axioms PairMinimum.magnitude_of_nonnegative
#print axioms PairMinimum.clear_magnitude_bound
#print axioms PairMinimum.sign_infinity
#print axioms PairMinimum.magnitude_infinity
#print axioms PairMinimum.infinity_ne_zero
#print axioms PairMinimum.positive_infinity_seed
#print axioms PairMinimum.numeric_step_matches_dyad
#print axioms PairMinimum.ordered_pair_reduction
#print axioms PairMinimum.minimum_by_pairs
#print axioms PairMinimum.quiet_changes_only_quiet_bit
#print axioms PairMinimum.quiet_preserves_sign
#print axioms PairMinimum.first_nan_left
#print axioms PairMinimum.first_nan_right
#print axioms PairMinimum.numeric_tie
#print axioms PairMinimum.signed_zero_pairs
#print axioms PairMinimum.boundary_examples
#print axioms PairMinimum.common_index_values
