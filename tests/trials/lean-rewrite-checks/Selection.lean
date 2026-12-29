import Std

/-!
Bitwise correctness of two-entry selection models for `numpy_sign` and
`numpy_angle` in `src/mojj/numpy_unary.mojo`.

The recipe side uses masked binary64 encodings and literal indexed arrays.
The independent reference decodes the sign, exponent, and fraction fields and
implements ordered IEEE comparison: NaNs are unordered, the two zeros compare
equal, unsigned magnitudes order nonnegative values (including infinity), and
their order reverses for negative values. Exponent/fraction lexicographic rank
is used for magnitude; no floating arithmetic or native oracle is involved.

Every BitVec 64 is admitted: both signs, normal and subnormal finite values,
both zeros and infinities, and all quiet/signaling NaN payloads. Equality is
bitwise, so preservation claims include NaN sign/payload and negative zero.

The boundary is a pure model. Correspondence with Mojo's bitcasts, ordered
comparisons, NaN handling, array indexing, Int64 representation, runtime and
compiler remains unproved. In particular, this does not prove native
refinement, exception flags, NaN quieting, shapes, dtypes, or evaluation order.
Only bundled Std is used; no custom axioms, native_decide, or proof holes.
-/
namespace Selection

abbrev Bits := BitVec 64

def posZero : Bits := 0x0000000000000000
def negZero : Bits := 0x8000000000000000
def posOne : Bits := 0x3ff0000000000000
def negOne : Bits := 0xbff0000000000000
def piBits : Bits := 0x400921fb54442d18

-- Actual two-item lookup, with a proved in-bounds Boolean index.
def lookupTwo (a b : Bits) (index : Bool) : Bits :=
  (#[a, b] : Array Bits)[index.toNat]'(by cases index <;> simp)

theorem lookupTwo_eq (a b : Bits) (index : Bool) :
    lookupTwo a b index = if index then b else a := by
  cases index <;> rfl

-- Selection recipes: choose an ordinary result, then optionally retain x.
def magnitude (x : Bits) : Bits := x &&& 0x7fffffffffffffff
def recipeNaN (x : Bits) : Bool := (0x7ff0000000000000 : Bits).ult (magnitude x)
def recipeZero (x : Bits) : Bool := magnitude x == 0
def signSelection (x : Bits) : Bits :=
  lookupTwo (lookupTwo posOne negOne x.msb) x (recipeNaN x || recipeZero x)
def angleSelection (x : Bits) : Bits :=
  lookupTwo (lookupTwo posZero piBits x.msb) x (recipeNaN x)

-- Independently decoded IEEE-754 binary64 fields and generic ordered compare.
def exponent (x : Bits) : Nat := x.toNat / 4503599627370496 % 2048
def fraction (x : Bits) : Nat := x.toNat % 4503599627370496
def negative (x : Bits) : Bool := decide (9223372036854775808 ≤ x.toNat)
def ieeeNaN (x : Bits) : Bool := decide (exponent x = 2047 ∧ fraction x ≠ 0)
def magnitudeRank (x : Bits) : Nat :=
  4503599627370496 * exponent x + fraction x

def orderedLT (x y : Bits) : Bool :=
  if ieeeNaN x || ieeeNaN y then false
  else if magnitudeRank x == 0 && magnitudeRank y == 0 then false
  else if negative x != negative y then negative x
  else if negative x then decide (magnitudeRank y < magnitudeRank x)
  else decide (magnitudeRank x < magnitudeRank y)

-- Native-shaped references: the branch order is the source's branch order.
def signReference (x : Bits) : Bits :=
  if orderedLT posZero x then posOne
  else if orderedLT x posZero then negOne
  else x
def angleReference (x : Bits) : Bits :=
  if ieeeNaN x then x else if negative x then piBits else posZero

theorem magnitude_nat (x : Bits) :
    (magnitude x).toNat = x.toNat % 9223372036854775808 := by
  change x.toNat &&& (2^63 - 1) = x.toNat % 2^63
  exact Nat.and_two_pow_sub_one_eq_mod _ _

theorem magnitudeRank_eq (x : Bits) : magnitudeRank x = (magnitude x).toNat := by
  have bound := x.isLt
  rw [magnitude_nat]
  simp only [magnitudeRank, exponent, fraction]
  omega

theorem negative_eq_msb (x : Bits) : negative x = x.msb := by
  simp [negative, BitVec.msb_eq_decide]

theorem recipeNaN_correct (x : Bits) : recipeNaN x = ieeeNaN x := by
  have he : exponent x < 2048 := Nat.mod_lt _ (by decide)
  have hf : fraction x < 4503599627370496 := Nat.mod_lt _ (by decide)
  have hm := magnitudeRank_eq x
  simp only [magnitudeRank] at hm
  apply Bool.eq_iff_iff.mpr
  simp only [recipeNaN, ieeeNaN, BitVec.ult_eq_decide, decide_eq_true_eq]
  change 9218868437227405312 < (magnitude x).toNat ↔ _
  omega

theorem recipeZero_correct (x : Bits) :
    recipeZero x = (magnitudeRank x == 0) := by
  apply Bool.eq_iff_iff.mpr
  simp only [recipeZero, beq_iff_eq, magnitudeRank_eq, BitVec.toNat_eq]
  rfl

theorem ordered_positive (x : Bits) :
    orderedLT posZero x =
      (!ieeeNaN x && !negative x && (magnitudeRank x != 0)) := by
  simp only [orderedLT]
  have hz : ieeeNaN posZero = false := by decide
  have hr : magnitudeRank posZero = 0 := by decide
  have hn : negative posZero = false := by decide
  rw [hz, hr, hn]
  cases ieeeNaN x <;> cases negative x <;>
    by_cases hzero : magnitudeRank x = 0 <;> simp_all
  apply Bool.eq_iff_iff.mpr
  simp only [decide_eq_true_eq, bne_iff_ne]
  omega

theorem ordered_negative (x : Bits) :
    orderedLT x posZero =
      (!ieeeNaN x && negative x && (magnitudeRank x != 0)) := by
  simp only [orderedLT]
  have hz : ieeeNaN posZero = false := by decide
  have hr : magnitudeRank posZero = 0 := by decide
  have hn : negative posZero = false := by decide
  rw [hz, hr, hn]
  cases ieeeNaN x <;> cases negative x <;>
    by_cases hzero : magnitudeRank x = 0 <;> simp_all

theorem sign_selection_correct (x : Bits) : signSelection x = signReference x := by
  simp only [signSelection, signReference, lookupTwo_eq, recipeNaN_correct,
    recipeZero_correct, ordered_positive, ordered_negative, negative_eq_msb]
  cases ieeeNaN x <;> cases x.msb <;> by_cases h : magnitudeRank x = 0 <;> simp [h]

theorem angle_selection_correct (x : Bits) : angleSelection x = angleReference x := by
  simp only [angleSelection, angleReference, lookupTwo_eq, recipeNaN_correct,
    negative_eq_msb]

-- Explicit preservation statements quantify over the original full encoding.
theorem sign_preserves_nan (x : Bits) (h : ieeeNaN x = true) :
    signSelection x = x := by
  simp [signSelection, lookupTwo_eq, recipeNaN_correct, h]

theorem angle_preserves_nan (x : Bits) (h : ieeeNaN x = true) :
    angleSelection x = x := by
  simp [angleSelection, lookupTwo_eq, recipeNaN_correct, h]

theorem sign_preserves_zero (x : Bits) (h : magnitudeRank x = 0) :
    signSelection x = x := by
  simp [signSelection, lookupTwo_eq, recipeZero_correct, h]

theorem sign_nonzero_nonNaN (x : Bits) (hnan : ieeeNaN x = false)
    (hzero : magnitudeRank x ≠ 0) :
    signSelection x = if negative x then negOne else posOne := by
  simp [signSelection, lookupTwo_eq, recipeNaN_correct, recipeZero_correct,
    hnan, hzero, negative_eq_msb]

theorem angle_nonNaN (x : Bits) (hnan : ieeeNaN x = false) :
    angleSelection x = if negative x then piBits else posZero := by
  simp [angleSelection, lookupTwo_eq, recipeNaN_correct, hnan, negative_eq_msb]

-- The integral source computes Int(value > 0) - Int(value < 0). Here
-- BitVec.toInt independently interprets all 64-bit two's-complement inputs.
def intSignSelection (x : Bits) : Bits :=
  lookupTwo (lookupTwo 1 0xffffffffffffffff x.msb) x (x == 0)
def intSignReference (x : Bits) : Bits :=
  BitVec.ofInt 64 ((if 0 < x.toInt then 1 else 0) - (if x.toInt < 0 then 1 else 0))

theorem int_sign_selection_correct (x : Bits) :
    intSignSelection x = intSignReference x := by
  have hneg : decide (x.toInt < 0) = x.msb := by
    simpa only [BitVec.slt, BitVec.toInt_zero] using (BitVec.slt_zero_eq_msb (x := x))
  by_cases hz : x = 0
  · subst x
    decide
  · have hnz : x.toInt ≠ 0 := by
      intro he
      apply hz
      apply BitVec.eq_of_toInt_eq
      change x.toInt = 0
      exact he
    have hbeq : (x == (0 : Bits)) = false := beq_eq_false_iff_ne.mpr hz
    rw [intSignSelection, lookupTwo_eq, lookupTwo_eq, hbeq]
    simp only [Bool.false_eq_true, ite_false]
    cases hs : x.msb
    · have hnneg : ¬x.toInt < 0 := by
        simpa only [hs, decide_eq_false_iff_not] using hneg
      have hp : 0 < x.toInt := by omega
      simp [intSignReference, hnneg, hp]
    · have hn : x.toInt < 0 := by
        simpa only [hs, decide_eq_true_eq] using hneg
      have hnp : ¬0 < x.toInt := by omega
      simp [intSignReference, hn, hnp]

-- Boundary examples supplement the universal theorems; these are checked by
-- kernel reduction, including the asymmetric angle of the two signed zeros.
theorem boundary_examples :
    signSelection posZero = posZero ∧
    signSelection negZero = negZero ∧
    angleSelection posZero = posZero ∧
    angleSelection negZero = piBits ∧
    signSelection 0x0000000000000001 = posOne ∧
    signSelection 0x8000000000000001 = negOne ∧
    signSelection 0x7ff0000000000000 = posOne ∧
    signSelection 0xfff0000000000000 = negOne ∧
    angleSelection 0x7ff0000000000000 = posZero ∧
    angleSelection 0xfff0000000000000 = piBits ∧
    signSelection 0x7ff0000000000001 = 0x7ff0000000000001 ∧
    angleSelection 0xfff80000000000ab = 0xfff80000000000ab ∧
    intSignSelection 0x8000000000000000 = 0xffffffffffffffff := by
  decide

end Selection

#print axioms Selection.sign_selection_correct
#print axioms Selection.angle_selection_correct
#print axioms Selection.sign_preserves_nan
#print axioms Selection.angle_preserves_nan
#print axioms Selection.sign_preserves_zero
#print axioms Selection.sign_nonzero_nonNaN
#print axioms Selection.angle_nonNaN
#print axioms Selection.int_sign_selection_correct
#print axioms Selection.boundary_examples
