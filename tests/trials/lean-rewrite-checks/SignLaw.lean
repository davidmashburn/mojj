import Selection

/-!
Monadic `sign` and `*` compute a nonzero bit minus twice the negative bit.
Adding the fill of an empty vector restores the Float64 type when needed.

Comparing against zero bypasses tolerance in predicates.mojo. We compare the
bit guards with Selection's decoded IEEE fields for every Float64 encoding.
The only possible integer results are -1, 0 and 1. Conversion to Float64 and
addition of positive zero use an exact table on those three values.

The list law assumes shape preservation and the usual empty-head fill.
It leaves evaluation order, allocation, malformed storage and floating-point
exception flags to separate checks.
-/
namespace SignLaw

abbrev Bits := BitVec 64

inductive Relation where
  | less | equal | greater | unordered
  deriving DecidableEq, Repr

def bitInt (b : Bool) : Int := if b then 1 else 0

def unequalBit : Relation → Bool
  | .equal => false
  | _ => true

def lessBit : Relation → Bool
  | .less => true
  | _ => false

-- Comparisons return Bool, double promotes Bool to Int, and minus produces Int.
def doubledNegative (r : Relation) : Int := bitInt (lessBit r) + bitInt (lessBit r)
def stage (r : Relation) : Int := bitInt (unequalBit r) - doubledNegative r

def fitsInt64 (n : Int) : Prop := -(2^63) ≤ n ∧ n ≤ 2^63 - 1

theorem arithmetic_fits (r : Relation) :
    fitsInt64 (bitInt (unequalBit r)) ∧
    fitsInt64 (bitInt (lessBit r)) ∧
    fitsInt64 (doubledNegative r) ∧
    fitsInt64 (stage r) ∧ fitsInt64 (stage r + 0) := by
  unfold fitsInt64
  cases r <;> decide

theorem stage_range (r : Relation) :
    stage r = -1 ∨ stage r = 0 ∨ stage r = 1 := by
  cases r <;> decide

-- Source _compare's exact-integer route: equality first, then signed less.
def sourceIntegerCompareZero (x : Int) : Relation :=
  if x == 0 then .equal else if x < 0 then .less else .greater

-- Zero fill is Int(0) for Int input and Bool(false), promoted to 0, for Bool.
def candidateIntegerValue (x : Int) : Int := stage (sourceIntegerCompareZero x) + 0

-- Native Times.monad uses the different source branch order: less, zero, other.
def nativeIntegerValue (x : Int) : Int :=
  if x < 0 then -1 else if x == 0 then 0 else 1

theorem integer_value_law (x : Int) :
    candidateIntegerValue x = nativeIntegerValue x := by
  by_cases hn : x < 0
  · have hz : x ≠ 0 := by omega
    simp [candidateIntegerValue, nativeIntegerValue, sourceIntegerCompareZero,
      stage, doubledNegative, bitInt, unequalBit, lessBit, hn, hz]
  · by_cases hz : x = 0 <;>
      simp [candidateIntegerValue, nativeIntegerValue, sourceIntegerCompareZero,
        stage, doubledNegative, bitInt, unequalBit, lessBit, hn, hz]

def candidateInt (x : Bits) : Bits := BitVec.ofInt 64 (candidateIntegerValue x.toInt)
def nativeInt (x : Bits) : Bits := BitVec.ofInt 64 (nativeIntegerValue x.toInt)

theorem int_law (x : Bits) : candidateInt x = nativeInt x := by
  simp only [candidateInt, nativeInt, integer_value_law]

def candidateBool (x : Bool) : Bits := BitVec.ofInt 64 (candidateIntegerValue (bitInt x))
def nativeBool (x : Bool) : Bits := BitVec.ofInt 64 (nativeIntegerValue (bitInt x))

theorem bool_law (x : Bool) : candidateBool x = nativeBool x := by
  simp only [candidateBool, nativeBool, integer_value_law]

-- Direct source comparison guards after specializing the right atom to +0.0.
-- NaN guard precedes zero equality, then the nonzero atom's sign determines order.
def sourceFloatCompareZero (x : Bits) : Relation :=
  if Selection.recipeNaN x then .unordered
  else if Selection.recipeZero x then .equal
  else if x.msb then .less else .greater

-- Decoded IEEE equality to positive zero, independent of the bit-mask guards.
def ieeeEqualZero (x : Bits) : Bool :=
  !Selection.ieeeNaN x && (Selection.magnitudeRank x == 0)

-- Native Times.float64_monad: ordered x < 0, then exact x == 0, else +1.
def nativeFloat (x : Bits) : Bits :=
  if Selection.orderedLT x Selection.posZero then Selection.negOne
  else if ieeeEqualZero x then Selection.posZero
  else Selection.posOne

-- All three cases are exactly representable. +0.0 is the source's empty-head fill.
-- The definition explicitly rejects values outside the three proved stage results.
def encodeAndAddZero (n : Int) : Option Bits :=
  if n == -1 then some Selection.negOne
  else if n == 0 then some Selection.posZero
  else if n == 1 then some Selection.posOne
  else none

def candidateFloatOption (x : Bits) : Option Bits :=
  encodeAndAddZero (stage (sourceFloatCompareZero x))

-- The total storage model is paired with the stronger theorem below, proving
-- the getD fallback is never used.
def candidateFloat (x : Bits) : Bits :=
  (candidateFloatOption x).getD Selection.posZero

theorem float_option_law (x : Bits) :
    candidateFloatOption x = some (nativeFloat x) := by
  cases hn : Selection.ieeeNaN x <;> cases hs : x.msb <;>
    by_cases hz : Selection.magnitudeRank x = 0 <;>
      simp [candidateFloatOption, sourceFloatCompareZero,
        Selection.recipeNaN_correct, Selection.recipeZero_correct,
        nativeFloat, Selection.ordered_negative, Selection.negative_eq_msb,
        ieeeEqualZero, hn, hs, hz, stage, doubledNegative, bitInt,
        unequalBit, lessBit, encodeAndAddZero]

theorem float_law (x : Bits) : candidateFloat x = nativeFloat x := by
  simp only [candidateFloat, float_option_law, Option.getD_some]

-- Include dtype promotion even when the list is empty.
inductive Storage where
  | ints (values : List Bits)
  | bools (values : List Bool)
  | floats (values : List Bits)
  deriving DecidableEq, Repr

def candidateStorage : Storage → Storage
  | .ints xs => .ints (xs.map candidateInt)
  | .bools xs => .ints (xs.map candidateBool)
  | .floats xs => .floats (xs.map candidateFloat)

def nativeStorage : Storage → Storage
  | .ints xs => .ints (xs.map nativeInt)
  | .bools xs => .ints (xs.map nativeBool)
  | .floats xs => .floats (xs.map nativeFloat)

theorem storage_law (s : Storage) : candidateStorage s = nativeStorage s := by
  cases s with
  | ints xs => exact congrArg Storage.ints (congrArg (fun f => xs.map f) (funext int_law))
  | bools xs => exact congrArg Storage.ints (congrArg (fun f => xs.map f) (funext bool_law))
  | floats xs => exact congrArg Storage.floats (congrArg (fun f => xs.map f) (funext float_law))

-- Both zeros map to positive zero and every NaN maps to positive one.
theorem nan_outputs_positive_one (x : Bits) (h : Selection.ieeeNaN x = true) :
    candidateFloat x = Selection.posOne := by
  rw [float_law]
  simp [nativeFloat, Selection.ordered_negative, ieeeEqualZero, h]

theorem zeros_output_positive_zero (x : Bits)
    (h : Selection.magnitudeRank x = 0) : candidateFloat x = Selection.posZero := by
  have hn : Selection.ieeeNaN x = false := by
    rw [← Selection.recipeNaN_correct]
    have hm := Selection.magnitudeRank_eq x
    rw [h] at hm
    have hmz : Selection.magnitude x = 0 := by
      apply BitVec.eq_of_toNat_eq
      change (Selection.magnitude x).toNat = 0
      exact hm.symm
    simp [Selection.recipeNaN, hmz]
  rw [float_law]
  simp [nativeFloat, Selection.ordered_negative, ieeeEqualZero, hn, h]

theorem nonzero_nonNaN_outputs_one (x : Bits)
    (hn : Selection.ieeeNaN x = false) (hz : Selection.magnitudeRank x ≠ 0) :
    candidateFloat x = if x.msb then Selection.negOne else Selection.posOne := by
  rw [float_law]
  simp [nativeFloat, Selection.ordered_negative, ieeeEqualZero,
    Selection.negative_eq_msb, hn, hz]

-- Kernel-reduced examples cover Int.MIN/MAX, Boolean promotion, signed zero,
-- both smallest subnormals, both infinities, and quiet/signaling NaNs of each sign.
theorem boundary_examples :
    candidateInt 0x8000000000000000 = 0xffffffffffffffff ∧
    candidateInt 0x7fffffffffffffff = 1 ∧
    candidateInt 0 = 0 ∧
    candidateBool false = 0 ∧ candidateBool true = 1 ∧
    candidateFloat 0x0000000000000000 = Selection.posZero ∧
    candidateFloat 0x8000000000000000 = Selection.posZero ∧
    candidateFloat 0x0000000000000001 = Selection.posOne ∧
    candidateFloat 0x8000000000000001 = Selection.negOne ∧
    candidateFloat 0x7ff0000000000000 = Selection.posOne ∧
    candidateFloat 0xfff0000000000000 = Selection.negOne ∧
    candidateFloat 0x7ff0000000000001 = Selection.posOne ∧
    candidateFloat 0xfff0000000000001 = Selection.posOne ∧
    candidateFloat 0x7ff80000000000ab = Selection.posOne ∧
    candidateFloat 0xfff80000000000ab = Selection.posOne := by
  decide

-- English `times` multiplies by one, so it preserves Int(2).
theorem english_times_is_a_different_monad :
    candidateIntegerValue 2 = 1 ∧ (1 : Int) * 2 = 2 ∧ candidateIntegerValue 2 ≠ 1 * 2 := by
  decide

-- NumPy sign has different native semantics (Selection.signReference preserves x).
theorem numpy_sign_is_a_different_monad :
    candidateFloat Selection.negZero ≠ Selection.signReference Selection.negZero ∧
    candidateFloat 0x7ff0000000000001 ≠ Selection.signReference 0x7ff0000000000001 := by
  decide

end SignLaw

#print axioms SignLaw.arithmetic_fits
#print axioms SignLaw.stage_range
#print axioms SignLaw.integer_value_law
#print axioms SignLaw.int_law
#print axioms SignLaw.bool_law
#print axioms SignLaw.float_option_law
#print axioms SignLaw.float_law
#print axioms SignLaw.storage_law
#print axioms SignLaw.nan_outputs_positive_one
#print axioms SignLaw.zeros_output_positive_zero
#print axioms SignLaw.nonzero_nonNaN_outputs_one
#print axioms SignLaw.boundary_examples
#print axioms SignLaw.english_times_is_a_different_monad
#print axioms SignLaw.numpy_sign_is_a_different_monad
