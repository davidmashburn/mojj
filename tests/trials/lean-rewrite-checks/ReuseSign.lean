import SignLaw
import GatherAbsolute
import FloatPredicates

/-!
Reuse ordinary `sign` in NumPy's sign and absolute recipes.

Int64 absolute is `right numpy.multiply sign`, using multiplication modulo
2^64, including at Int64.MIN. Float64 sign is
`((numpy.isnan or numpy.logical_not) gather (sign append right)) rank 0`:
the Boolean selects one of two scalar cells `[sign y, y]`. Int64 sign is `sign`.

The proofs relate these definitions to the lookup recipes in Selection and
GatherAbsolute.
This is a pure value/storage model. Parser/rank traversal, shape preservation,
native operation refinement and floating-point status are separate obligations.
-/
namespace ReuseSign

abbrev Bits := BitVec 64

-- Only zero differs from the old absolute table's +1 multiplier.
def intAbsolute (y : Bits) : Bits := y * SignLaw.candidateInt y

theorem int_absolute_eq_lookup_recipe (y : Bits) :
    intAbsolute y = GatherAbsolute.intCandidate y := by
  by_cases hz : y = 0
  · subst y
    decide
  · have hnz : y.toInt ≠ 0 := by
      intro h
      exact hz (BitVec.eq_of_toInt_eq (by simpa using h))
    simp only [intAbsolute, SignLaw.int_law, SignLaw.nativeInt,
      SignLaw.nativeIntegerValue, GatherAbsolute.intCandidate,
      GatherAbsolute.gather_sign, GatherAbsolute.intLessZero]
    by_cases hn : y.toInt < 0 <;> simp [hn, hnz]

theorem int_absolute (y : Bits) : intAbsolute y = Absolute.intNativeAbs y :=
  (int_absolute_eq_lookup_recipe y).trans (GatherAbsolute.int_candidate y)

theorem int_absolute_min :
    intAbsolute (BitVec.intMin 64) = BitVec.intMin 64 := by
  rw [int_absolute_eq_lookup_recipe]
  exact GatherAbsolute.int_min_candidate

def numpyAbsolute : Absolute.Scalar → Absolute.Scalar
  | .bool y => .bool y
  | .float64 y => .float64 (Absolute.floatCandidate y)
  | .int64 y => .int64 (intAbsolute y)

theorem numpy_absolute_eq_lookup_recipe (y : Absolute.Scalar) :
    numpyAbsolute y = GatherAbsolute.numpyAbsoluteCandidate y := by
  cases y with
  | bool y => rfl
  | float64 y => rfl
  | int64 y => exact congrArg Absolute.Scalar.int64 (int_absolute_eq_lookup_recipe y)

theorem numpy_absolute (y : Absolute.Scalar) :
    numpyAbsolute y = Absolute.numpyAbsoluteReference y :=
  (numpy_absolute_eq_lookup_recipe y).trans (GatherAbsolute.numpy_absolute_candidate y)

theorem numpy_absolute_array (ys : Array Absolute.Scalar) :
    ys.map numpyAbsolute = ys.map Absolute.numpyAbsoluteReference :=
  congrArg (fun f => ys.map f) (funext numpy_absolute)

-- The integral native NumPy reference uses positive-bit minus negative-bit.
theorem integer_sign (y : Int) :
    SignLaw.candidateIntegerValue y =
      (if 0 < y then 1 else 0) - (if y < 0 then 1 else 0) := by
  rw [SignLaw.integer_value_law]
  by_cases hn : y < 0 <;> by_cases hz : y = 0 <;> by_cases hp : 0 < y <;>
    simp_all [SignLaw.nativeIntegerValue] <;> omega

theorem int_sign (y : Bits) :
    SignLaw.candidateInt y = Selection.intSignReference y := by
  simp only [SignLaw.candidateInt, Selection.intSignReference, integer_sign]

theorem int_sign_eq_lookup_recipe (y : Bits) :
    SignLaw.candidateInt y = Selection.intSignSelection y :=
  (int_sign y).trans (Selection.int_sign_selection_correct y).symm

-- Native NumPy classifiers, with the same guard as the older lookup model.
def floatGuard (y : Bits) : Bool :=
  FloatPredicates.isNaN y || FloatPredicates.logicalNot y

theorem float_guard_eq_lookup_guard (y : Bits) :
    floatGuard y = (Selection.recipeNaN y || Selection.recipeZero y) := by
  simp [floatGuard, FloatPredicates.isNaN, FloatPredicates.logicalNot,
    FloatPredicates.magnitude, Selection.recipeNaN, Selection.recipeZero,
    Selection.magnitude, bne]

-- rank 0 makes these the two scalar cells selected by the Boolean guard.
def floatSign (y : Bits) : Bits :=
  Selection.lookupTwo (SignLaw.candidateFloat y) y
    (floatGuard y)

theorem float_sign_eq_lookup_recipe (y : Bits) :
    floatSign y = Selection.signSelection y := by
  cases hn : Selection.ieeeNaN y <;> cases hs : y.msb <;>
    by_cases hz : Selection.magnitudeRank y = 0 <;>
      simp [floatSign, float_guard_eq_lookup_guard, Selection.signSelection,
        Selection.lookupTwo_eq, SignLaw.float_law, SignLaw.nativeFloat,
        SignLaw.ieeeEqualZero, Selection.recipeNaN_correct,
        Selection.recipeZero_correct, Selection.ordered_negative,
        Selection.negative_eq_msb, hn, hs, hz]

theorem float_sign (y : Bits) : floatSign y = Selection.signReference y :=
  (float_sign_eq_lookup_recipe y).trans (Selection.sign_selection_correct y)

theorem float_sign_preserves_nan (y : Bits) (hn : Selection.ieeeNaN y = true) :
    floatSign y = y := by
  rw [float_sign_eq_lookup_recipe]
  exact Selection.sign_preserves_nan y hn

theorem float_sign_preserves_zero (y : Bits) (hz : Selection.magnitudeRank y = 0) :
    floatSign y = y := by
  rw [float_sign_eq_lookup_recipe]
  exact Selection.sign_preserves_zero y hz

theorem float_sign_array (ys : Array Bits) :
    ys.map floatSign = ys.map Selection.signReference :=
  congrArg (fun f => ys.map f) (funext float_sign)

theorem int_sign_array (ys : Array Bits) :
    ys.map SignLaw.candidateInt = ys.map Selection.intSignReference :=
  congrArg (fun f => ys.map f) (funext int_sign)

end ReuseSign

#print axioms ReuseSign.int_absolute_eq_lookup_recipe
#print axioms ReuseSign.int_absolute
#print axioms ReuseSign.int_absolute_min
#print axioms ReuseSign.numpy_absolute_eq_lookup_recipe
#print axioms ReuseSign.numpy_absolute
#print axioms ReuseSign.numpy_absolute_array
#print axioms ReuseSign.integer_sign
#print axioms ReuseSign.int_sign
#print axioms ReuseSign.int_sign_eq_lookup_recipe
#print axioms ReuseSign.float_guard_eq_lookup_guard
#print axioms ReuseSign.float_sign_eq_lookup_recipe
#print axioms ReuseSign.float_sign
#print axioms ReuseSign.float_sign_preserves_nan
#print axioms ReuseSign.float_sign_preserves_zero
#print axioms ReuseSign.float_sign_array
#print axioms ReuseSign.int_sign_array
