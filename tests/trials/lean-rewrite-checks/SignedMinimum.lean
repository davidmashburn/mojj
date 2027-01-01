import PairMinimum
import Std

/-!
Whole-array minimum on a nonempty Float64 lane without NaNs

  ((min insert) numpy.copysign
    ((min insert) of (1.0 bind numpy.copysign))) of ravel

The first right fold selects the least value, taking the right input on
ties. The second selects the least sign unit, -1.0 if any sign bit is set.
Copying that sign onto the first result restores the negative-zero tie rule.

The target `PairMinimum.minimumReduction` returns a singleton unchanged and
starts longer left scans at positive infinity. The proof compares complete
binary64 encodings, including signed zeros and infinities. It constructs
an integer ordering from the sign and magnitude bits.

The model assumes the primitives implement the stated comparisons and bit
operations. It excludes NaN handling, empty-input errors, ravel layout,
compiler dispatch, floating-point flags and traps.
-/
namespace SignedMinimum

open PairMinimum

def ordinaryMin (a b : Bits) : Bits := if less a b then a else b

def one : Bits := 0x3ff0000000000000
def negativeOne : Bits := 0xbff0000000000000
def signUnit (a : Bits) : Bits := copySign one a

def rank (a : Bits) : Int :=
  if sign a then -((magnitude a).toNat : Int) else (magnitude a).toNat

private theorem magnitude_nat (a : Bits) :
    (magnitude a).toNat = a.toNat % 9223372036854775808 := by
  change a.toNat &&& (2^63 - 1) = a.toNat % 2^63
  exact Nat.and_two_pow_sub_one_eq_mod _ _

private theorem int_magnitude (a : Bits) :
    a.toInt = ((magnitude a).toNat : Int) -
      (if sign a then 9223372036854775808 else 0) := by
  have hm := magnitude_nat a
  have hb := a.isLt
  have hs := BitVec.msb_eq_decide a
  rw [BitVec.toInt_eq_msb_cond]
  cases h : a.msb <;> simp [sign, h] at hs ⊢ <;> omega

theorem bits_ext (a b : Bits) (sameSign : sign a = sign b)
    (sameMagnitude : (magnitude a).toNat = (magnitude b).toNat) : a = b := by
  apply BitVec.eq_of_toInt_eq
  simp only [int_magnitude, sameSign, sameMagnitude]

theorem magnitude_of_rank_eq (a b : Bits) (same : rank a = rank b) :
    magnitude a = magnitude b := by
  apply BitVec.eq_of_toNat_eq
  cases ha : sign a <;> cases hb : sign b <;> simp [rank, ha, hb] at same <;> omega

theorem rank_sign_ext (a b : Bits) (sameRank : rank a = rank b)
    (sameSign : sign a = sign b) : a = b := by
  exact bits_ext a b sameSign (congrArg BitVec.toNat (magnitude_of_rank_eq a b sameRank))

theorem less_rank (a b : Bits) : less a b = decide (rank a < rank b) := by
  apply Bool.eq_iff_iff.mpr
  cases ha : sign a <;> cases hb : sign b <;>
    simp [less, rank, ha, hb, BitVec.lt_def, ← BitVec.toNat_inj] <;> omega

theorem ordinary_rank (a b : Bits) :
    rank (ordinaryMin a b) = min (rank a) (rank b) := by
  unfold ordinaryMin
  rw [less_rank]
  split <;> simp_all [Int.min_def] <;> omega

theorem native_rank (a b : Bits) :
    rank (numericMinimum a b) = min (rank a) (rank b) := by
  unfold numericMinimum
  rw [less_rank, less_rank]
  repeat' split
  all_goals simp_all [Int.min_def] <;> omega

theorem native_sign (a b : Bits) :
    sign (numericMinimum a b) = (sign a || sign b) := by
  unfold numericMinimum
  repeat' split
  all_goals cases ha : sign a <;> cases hb : sign b <;> simp_all [less]

theorem numericMinimum_associative (a b c : Bits) :
    numericMinimum (numericMinimum a b) c = numericMinimum a (numericMinimum b c) := by
  apply rank_sign_ext
  · simp only [native_rank, Int.min_assoc]
  · simp only [native_sign, Bool.or_assoc]

theorem copySign_magnitude (a b : Bits) : magnitude (copySign a b) = magnitude a := by
  change (((a &&& ~~~signMask) ||| (b &&& signMask)) &&& ~~~signMask) = a &&& ~~~signMask
  ext i h
  simp only [BitVec.getElem_and, BitVec.getElem_or, BitVec.getElem_not]
  cases a[i] <;> cases b[i] <;> cases signMask[i] <;> decide

theorem copySign_sign (a b : Bits) : sign (copySign a b) = sign b := by
  have hm : magnitudeMask.msb = false := by decide
  have hs : signMask.msb = true := by decide
  simp only [sign, copySign, BitVec.msb_or, BitVec.msb_and, hm, hs,
    Bool.and_false, Bool.and_true, Bool.false_or]

theorem copySign_restore (a source expected : Bits)
    (sameMagnitude : magnitude a = magnitude expected)
    (sameSign : sign source = sign expected) : copySign a source = expected := by
  apply bits_ext
  · rw [copySign_sign, sameSign]
  · rw [copySign_magnitude, sameMagnitude]

theorem signUnit_form (a : Bits) :
    signUnit a = if sign a then negativeOne else one := by
  unfold signUnit
  apply bits_ext
  · rw [copySign_sign]
    cases sign a <;> decide
  · rw [copySign_magnitude]
    cases sign a <;> decide

theorem signUnit_native (a b : Bits) :
    ordinaryMin (signUnit a) (signUnit b) = signUnit (numericMinimum a b) := by
  rw [signUnit_form, signUnit_form, signUnit_form, native_sign]
  cases sign a <;> cases sign b <;> decide

theorem sign_signUnit (a : Bits) : sign (signUnit a) = sign a := copySign_sign one a

def right1 (op : Bits → Bits → Bits) (first : Bits) : List Bits → Bits
  | [] => first
  | second :: rest => op first (right1 op second rest)

def insert (op : Bits → Bits → Bits) : List Bits → Option Bits
  | [] => none
  | first :: rest => some (right1 op first rest)

def candidate (values : List Bits) : Option Bits :=
  match insert ordinaryMin values, insert ordinaryMin (values.map signUnit) with
  | some value, some source => some (copySign value source)
  | _, _ => none

theorem ordinary_native_right_rank (first : Bits) (rest : List Bits) :
    rank (right1 ordinaryMin first rest) = rank (right1 numericMinimum first rest) := by
  induction rest generalizing first with
  | nil => rfl
  | cons second rest ih => simp only [right1, ordinary_rank, native_rank, ih]

theorem signs_native_right (first : Bits) (rest : List Bits) :
    right1 ordinaryMin (signUnit first) (rest.map signUnit) =
      signUnit (right1 numericMinimum first rest) := by
  induction rest generalizing first with
  | nil => rfl
  | cons second rest ih => simp only [right1, List.map_cons, ih, signUnit_native]

private theorem op_foldl (op : Bits → Bits → Bits)
    (assoc : ∀ a b c, op (op a b) c = op a (op b c))
    (a b : Bits) (values : List Bits) :
    op a (values.foldl op b) = values.foldl op (op a b) := by
  induction values generalizing b with
  | nil => rfl
  | cons value rest ih => simp only [List.foldl_cons, ih, assoc]

theorem native_right_eq_left (first : Bits) (rest : List Bits) :
    right1 numericMinimum first rest = rest.foldl numericMinimum first := by
  induction rest generalizing first with
  | nil => rfl
  | cons second rest ih =>
    simp only [right1, ih, List.foldl_cons]
    exact op_foldl numericMinimum numericMinimum_associative first second rest

theorem candidate_first_seeded (first : Bits) (rest : List Bits) :
    candidate (first :: rest) = some (rest.foldl numericMinimum first) := by
  have sameMagnitude := magnitude_of_rank_eq _ _ (ordinary_native_right_rank first rest)
  simp only [candidate, insert, List.map_cons]
  rw [signs_native_right]
  rw [copySign_restore _ _ _ sameMagnitude (sign_signUnit _), native_right_eq_left]

theorem scan_eq_foldl (result : Bits) (values : List Bits)
    (clear : ∀ value ∈ values, nan value = false) :
    scan result values = values.foldl numericMinimum result := by
  induction values generalizing result with
  | nil => rfl
  | cons value rest ih =>
    have head := clear value (by simp)
    have tail : ∀ item ∈ rest, nan item = false := by
      intro item member
      exact clear item (by simp [member])
    simp only [scan, head, Bool.false_eq_true, ↓reduceIte, List.foldl_cons]
    exact ih _ tail

private theorem scan_seed_first (first : Bits) (rest : List Bits)
    (clear : nan first = false) :
    scan positiveInfinity (first :: rest) = scan first rest := by
  rw [scan]
  simp only [clear, Bool.false_eq_true, ↓reduceIte, positive_infinity_seed first clear]

theorem native_reduction_first_seeded (first : Bits) (rest : List Bits)
    (firstClear : nan first = false)
    (restClear : ∀ value ∈ rest, nan value = false) :
    minimumReduction (first :: rest) = some (rest.foldl numericMinimum first) := by
  cases rest with
  | nil => rfl
  | cons second rest =>
    change some (scan positiveInfinity (first :: second :: rest)) = _
    rw [scan_seed_first first (second :: rest) firstClear,
      scan_eq_foldl first (second :: rest) restClear]

-- Main law: every finite nonempty list of non-NaN binary64 encodings.
-- The conclusion compares complete output encodings and wrappers.
theorem candidate_eq_minimumReduction (first : Bits) (rest : List Bits)
    (clear : ∀ value ∈ first :: rest, nan value = false) :
    candidate (first :: rest) = minimumReduction (first :: rest) := by
  rw [candidate_first_seeded, native_reduction_first_seeded]
  · exact clear first (by simp)
  · intro value member
    exact clear value (by simp [member])

theorem signed_zero_examples :
    candidate [0x0000000000000000, 0x8000000000000000] = some 0x8000000000000000 ∧
    candidate [0x8000000000000000, 0x0000000000000000] = some 0x8000000000000000 ∧
    candidate [0x0000000000000000, 0x8000000000000000, 0x0000000000000000] =
      some 0x8000000000000000 ∧
    candidate [0x8000000000000000] = some 0x8000000000000000 := by decide

theorem infinity_examples :
    candidate [positiveInfinity, 0xfff0000000000000] = some 0xfff0000000000000 ∧
    candidate [positiveInfinity, positiveInfinity] = some positiveInfinity ∧
    candidate [0xfff0000000000000, 0x0000000000000000] = some 0xfff0000000000000 := by decide

end SignedMinimum

#print axioms SignedMinimum.bits_ext
#print axioms SignedMinimum.magnitude_of_rank_eq
#print axioms SignedMinimum.rank_sign_ext
#print axioms SignedMinimum.less_rank
#print axioms SignedMinimum.ordinary_rank
#print axioms SignedMinimum.native_rank
#print axioms SignedMinimum.native_sign
#print axioms SignedMinimum.numericMinimum_associative
#print axioms SignedMinimum.copySign_magnitude
#print axioms SignedMinimum.copySign_sign
#print axioms SignedMinimum.copySign_restore
#print axioms SignedMinimum.signUnit_form
#print axioms SignedMinimum.signUnit_native
#print axioms SignedMinimum.sign_signUnit
#print axioms SignedMinimum.ordinary_native_right_rank
#print axioms SignedMinimum.signs_native_right
#print axioms SignedMinimum.native_right_eq_left
#print axioms SignedMinimum.candidate_first_seeded
#print axioms SignedMinimum.scan_eq_foldl
#print axioms SignedMinimum.native_reduction_first_seeded
#print axioms SignedMinimum.candidate_eq_minimumReduction
#print axioms SignedMinimum.signed_zero_examples
#print axioms SignedMinimum.infinity_examples
