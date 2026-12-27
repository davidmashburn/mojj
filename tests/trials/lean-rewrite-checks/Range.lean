import Init

/-!
Value model of `_Extremum`, `_Ptp`, and their scalar paths in
`src/mojj/numpy_extrema.mojo`. A list is one lane in logical traversal order;
`numpy_reductions.mojo` supplies that order and applies the scalar path separately.

The carrier can be binary64 encodings, so equality need not discard NaN signs,
payloads, or zero signs. Float64 operations are parameters, not real arithmetic.
The four laws below are the exact arithmetic obligations used by the proof.
In particular, a singleton extremum preserves even a signaling NaN unchanged,
so its subtraction obligation differs from the quieted-NaN obligation.

This proves conditional value equivalence of a manually translated lane model.
It does not establish the laws for LLVM/Mojo Float64 operations, nor verify
lane extraction, validation, shape/axis handling, dispatch, exception flags,
traps, or compiler behavior. Empty lanes are rejected outside these kernels.
-/
namespace Range

universe u

structure Float64Ops (F : Type u) where
  isNaN : F → Bool
  quietNaN : F → F
  negativeInfinity : F
  positiveInfinity : F
  maximum : F → F → F
  minimum : F → F → F
  subtract : F → F → F

structure Float64Laws {F : Type u} (ops : Float64Ops F) : Prop where
  -- Quantifies over every classified NaN, including signed signaling NaNs.
  nanSelfSubtract : ∀ value, ops.isNaN value = true →
    ops.subtract value value = ops.quietNaN value
  -- Both longer extrema lanes return this same first quieted NaN.
  quietNaNSelfSubtract : ∀ value, ops.isNaN value = true →
    ops.subtract (ops.quietNaN value) (ops.quietNaN value) = ops.quietNaN value
  -- These include all non-NaNs: finite values, signed zeros, and infinities.
  maximumSeed : ∀ value, ops.isNaN value = false →
    ops.maximum ops.negativeInfinity value = value
  minimumSeed : ∀ value, ops.isNaN value = false →
    ops.minimum ops.positiveInfinity value = value

variable {F : Type u}

-- The ordinary, NaN-propagating extremum loop; no skip-NaN variant is modeled.
def extremumScan (ops : Float64Ops F) (combine : F → F → F) : List F → F → F
  | [], result => result
  | value :: rest, result =>
      if ops.isNaN value then ops.quietNaN value
      else extremumScan ops combine rest (combine result value)

def maximumLane (ops : Float64Ops F) : List F → F
  | [value] => value
  | values => extremumScan ops ops.maximum values ops.negativeInfinity

def minimumLane (ops : Float64Ops F) : List F → F
  | [value] => value
  | values => extremumScan ops ops.minimum values ops.positiveInfinity

def separateRange (ops : Float64Ops F) (values : List F) : F :=
  ops.subtract (maximumLane ops values) (minimumLane ops values)

-- One traversal, preserving each extremum's order and returning at the first NaN.
def rangeScan (ops : Float64Ops F) : List F → F → F → F
  | [], maximum, minimum => ops.subtract maximum minimum
  | value :: rest, maximum, minimum =>
      if ops.isNaN value then ops.quietNaN value
      else rangeScan ops rest (ops.maximum maximum value) (ops.minimum minimum value)

def rangeLane (ops : Float64Ops F) (values : List F) : F :=
  rangeScan ops values ops.negativeInfinity ops.positiveInfinity

def scalarRange (ops : Float64Ops F) (value : F) : F :=
  if ops.isNaN value then ops.quietNaN value else ops.subtract value value

-- Fusing the two loops needs only the quieted-NaN subtraction equation.
-- Numeric operations need no associativity, ordering, or rounding assumptions.
theorem scan_agrees (ops : Float64Ops F)
    (quietNaNSelfSubtract : ∀ value, ops.isNaN value = true →
      ops.subtract (ops.quietNaN value) (ops.quietNaN value) = ops.quietNaN value)
    (values : List F) (maximum minimum : F) :
    rangeScan ops values maximum minimum =
      ops.subtract (extremumScan ops ops.maximum values maximum)
        (extremumScan ops ops.minimum values minimum) := by
  induction values generalizing maximum minimum with
  | nil => rfl
  | cons value rest ih =>
      cases nan : ops.isNaN value with
      | false =>
          simp only [rangeScan, extremumScan, nan, Bool.false_eq_true, ite_false]
          exact ih _ _
      | true =>
          simp only [rangeScan, extremumScan, nan, ite_true]
          exact (quietNaNSelfSubtract value nan).symm

theorem scalar_agrees (ops : Float64Ops F) (laws : Float64Laws ops) (value : F) :
    scalarRange ops value = ops.subtract value value := by
  cases nan : ops.isNaN value with
  | false => simp only [scalarRange, nan, Bool.false_eq_true, ite_false]
  | true =>
      simp only [scalarRange, nan, ite_true]
      exact (laws.nanSelfSubtract value nan).symm

-- Unlike the extrema kernels, the range kernel has no singleton bypass.
theorem singleton_agrees_scalar (ops : Float64Ops F)
    (laws : Float64Laws ops) (value : F) :
    rangeLane ops [value] = scalarRange ops value := by
  cases nan : ops.isNaN value with
  | false =>
      simp only [rangeLane, rangeScan, scalarRange, nan, Bool.false_eq_true, ite_false]
      rw [laws.maximumSeed value nan, laws.minimumSeed value nan]
  | true => simp only [rangeLane, rangeScan, scalarRange, nan, ite_true]

-- Every nonempty lane, including singleton numbers and signed NaNs.
theorem nonempty_lane_agrees (ops : Float64Ops F) (laws : Float64Laws ops)
    (head : F) (tail : List F) :
    rangeLane ops (head :: tail) = separateRange ops (head :: tail) := by
  cases tail with
  | nil =>
      change rangeLane ops [head] = ops.subtract head head
      rw [singleton_agrees_scalar ops laws head, scalar_agrees ops laws head]
  | cons next rest =>
      change rangeScan ops (head :: next :: rest) ops.negativeInfinity ops.positiveInfinity =
        ops.subtract
          (extremumScan ops ops.maximum (head :: next :: rest) ops.negativeInfinity)
          (extremumScan ops ops.minimum (head :: next :: rest) ops.positiveInfinity)
      exact scan_agrees ops laws.quietNaNSelfSubtract _ _ _

end Range

#print axioms Range.scan_agrees
#print axioms Range.scalar_agrees
#print axioms Range.singleton_agrees_scalar
#print axioms Range.nonempty_lane_agrees
