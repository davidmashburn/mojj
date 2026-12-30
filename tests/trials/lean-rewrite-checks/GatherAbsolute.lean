import Absolute

/-!
Typed NumPy absolute with a two-entry sign table.

Bool uses `right` and Float64 uses `numpy.copysign bind 1.0`. Int64 uses
`right numpy.multiply ((gather bind 1 _1) of (less bind 0))`.
The comparison Boolean indexes `[1, -1]` as 0/1. BitVec multiplication
wraps modulo 2^64, including at Int64.MIN. Float64 reuses Absolute's
bitwise model, covering signed zeros, infinities and all NaN encodings.

The array results assume elementwise evaluation on an unchanged shape.
Native operation refinement, dispatch/coercion, broadcasting and floating
status flags remain outside this pure encoding model.
-/
namespace GatherAbsolute
open TypedNegation Absolute

def signTable : Array Bits := #[1, -1]
def boolIndex (value : Bool) : Nat := value.toNat
def intLessZero (y : Bits) : Bool := decide (y.toInt < 0)

theorem bool_index_values : boolIndex false = 0 ∧ boolIndex true = 1 := by decide

theorem valid_index (value : Bool) : boolIndex value < signTable.size := by
  cases value <;> decide

def gatherSign (value : Bool) : Bits := signTable[boolIndex value]'(valid_index value)

theorem gather_sign (value : Bool) :
    gatherSign value = if value then (-1 : Bits) else 1 := by
  cases value <;> rfl

theorem int_less_zero (y : Bits) : intLessZero y = y.msb := by
  exact BitVec.msb_eq_toInt.symm

def intCandidate (y : Bits) : Bits := y * gatherSign (intLessZero y)

theorem int_candidate (y : Bits) : intCandidate y = intNativeAbs y := by
  simp only [intCandidate, gather_sign, int_less_zero, intNativeAbs, BitVec.abs_eq]
  cases y.msb with
  | false =>
    simp only [Bool.false_eq_true, ite_false]
    change y * 1#64 = y
    exact BitVec.mul_one y
  | true =>
    simp only [ite_true]
    change y * -(1#64) = -y
    rw [BitVec.mul_neg, BitVec.mul_one]

theorem int_min_candidate :
    intCandidate (BitVec.intMin 64) = BitVec.intMin 64 := by
  rw [int_candidate]
  simp [intNativeAbs]

def numpyAbsoluteCandidate : Scalar → Scalar
  | .bool y => .bool y
  | .float64 y => .float64 (floatCandidate y)
  | .int64 y => .int64 (intCandidate y)

theorem numpy_absolute_candidate (y : Scalar) :
    numpyAbsoluteCandidate y = numpyAbsoluteReference y := by
  cases y with
  | bool y => rfl
  | float64 y => simp only [numpyAbsoluteCandidate, numpyAbsoluteReference,
      float_candidate]
  | int64 y => simp only [numpyAbsoluteCandidate, numpyAbsoluteReference,
      int_candidate]

theorem numpy_absolute_list (ys : List Scalar) :
    ys.map numpyAbsoluteCandidate = ys.map numpyAbsoluteReference := by
  have equal : numpyAbsoluteCandidate = numpyAbsoluteReference :=
    funext numpy_absolute_candidate
  rw [equal]

theorem numpy_absolute_array (ys : Array Scalar) :
    ys.map numpyAbsoluteCandidate = ys.map numpyAbsoluteReference := by
  have equal : numpyAbsoluteCandidate = numpyAbsoluteReference :=
    funext numpy_absolute_candidate
  rw [equal]

theorem numpy_absolute_pointwise (ys : Array Scalar) (i : Fin ys.size) :
    numpyAbsoluteCandidate ys[i] = numpyAbsoluteReference ys[i] :=
  numpy_absolute_candidate ys[i]

end GatherAbsolute

#print axioms GatherAbsolute.bool_index_values
#print axioms GatherAbsolute.valid_index
#print axioms GatherAbsolute.gather_sign
#print axioms GatherAbsolute.int_less_zero
#print axioms GatherAbsolute.int_candidate
#print axioms GatherAbsolute.int_min_candidate
#print axioms GatherAbsolute.numpy_absolute_candidate
#print axioms GatherAbsolute.numpy_absolute_list
#print axioms GatherAbsolute.numpy_absolute_array
#print axioms GatherAbsolute.numpy_absolute_pointwise
