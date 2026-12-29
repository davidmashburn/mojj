import Std.Tactic

/-!
Scalar model of predicates.mojo, numpy_predicates.mojo and numpy_truth.mojo.
No Mojo, LLVM, hardware, shape lifting, noun coercion, or exception behavior is
verified here. Every Float64 bit pattern is admitted, including signaling NaNs.
The integer rank of an IEEE magnitude preserves exact equality and raw ordering;
it is not the magnitude's numerical value. Rounded tolerance arithmetic is
abstracted by an arbitrary nonnegative lower-bound rank. In particular, the
proofs do not establish equivalence to Mojo's multiplication or std.math.isnan.
-/

namespace ComparisonBodies

inductive Relation where
  | less | equal | greater | unordered
  deriving DecidableEq, Repr

namespace Relation

def swap : Relation → Relation
  | .less => .greater
  | .equal => .equal
  | .greater => .less
  | .unordered => .unordered

def equalBit : Relation → Bool
  | .equal => true
  | _ => false

def unequalBit : Relation → Bool
  | .equal => false
  | _ => true

def lessBit : Relation → Bool
  | .less => true
  | _ => false

def lessEqualBit : Relation → Bool
  | .less | .equal => true
  | _ => false

def greaterEqualBit : Relation → Bool
  | .greater | .equal => true
  | _ => false

end Relation

def bitInt (b : Bool) : Int := if b then 1 else 0

/-- `less bind 1` on a Boolean result, using the numeric Bool embedding. -/
def lessBindOne (b : Bool) : Bool := decide (bitInt b < 1)

theorem less_equal_body (r : Relation) :
    r.lessEqualBit = (r.lessBit || r.equalBit) := by cases r <;> rfl

theorem greater_equal_body (r : Relation) :
    r.greaterEqualBit = r.swap.lessEqualBit := by cases r <;> rfl

theorem unequal_body (r : Relation) :
    r.unequalBit = lessBindOne r.equalBit := by cases r <;> decide

/-- The source's equality-first, less-second, greater-third dispatch. -/
def relationOf (eq lt gt : Bool) : Relation :=
  if eq then .equal else if lt then .less else if gt then .greater else .unordered

theorem relationOf_swap (eq lt gt : Bool)
    (h : ¬ (lt = true ∧ gt = true)) :
    relationOf eq gt lt = (relationOf eq lt gt).swap := by
  cases eq <;> cases lt <;> cases gt <;> simp_all [relationOf, Relation.swap]

theorem relationOf_equal (eq lt gt : Bool) :
    (relationOf eq lt gt).equalBit = eq := by
  cases eq <;> cases lt <;> cases gt <;> rfl

abbrev Float64Bits := BitVec 64

def positiveZero : Float64Bits := 0
def magnitude (x : Float64Bits) : Nat := (x &&& 0x7fffffffffffffff).toNat
def signBit (x : Float64Bits) : Bool := x.getLsbD 63
def infinityMagnitude : Nat := 0x7ff0000000000000

/-- Same sign-cleared bit guard as NumPy's `_test[NAN]`. -/
def isNaN (x : Float64Bits) : Bool := decide (infinityMagnitude < magnitude x)
def isInfinite (x : Float64Bits) : Bool := decide (magnitude x = infinityMagnitude)

/-- A signed rank for IEEE raw ordering; both signed zeros have rank zero. -/
def orderKey (x : Float64Bits) : Int :=
  if signBit x then -(Int.ofNat (magnitude x)) else Int.ofNat (magnitude x)

/-- `x < 0.0`, distinct from the sign bit at negative zero. -/
def negative (x : Float64Bits) : Bool := decide (orderKey x < 0)

def exactEqual (x y : Float64Bits) : Bool :=
  decide (isNaN x = false ∧ isNaN y = false ∧ orderKey x = orderKey y)

/- The lower bound is a Nat, so is nonnegative. Its argument is the larger
   sign-cleared magnitude rank. An actual nonnegative rounded Float64 bound can
   be represented by its magnitude rank. No other arithmetic law is assumed. -/
def tolerantEqual (lowerBound : Nat → Nat) (x y : Float64Bits) : Bool :=
  if exactEqual x y then true else
  decide (isNaN x = false ∧ isNaN y = false ∧
    isInfinite x = false ∧ isInfinite y = false ∧ negative x = negative y ∧
    lowerBound (max (magnitude x) (magnitude y)) < min (magnitude x) (magnitude y))

def rawLess (x y : Float64Bits) : Bool :=
  decide (isNaN x = false ∧ isNaN y = false ∧ orderKey x < orderKey y)

def compareFloat (lowerBound : Nat → Nat) (x y : Float64Bits) : Relation :=
  relationOf (tolerantEqual lowerBound x y) (rawLess x y) (rawLess y x)

theorem exactEqual_symmetric (x y : Float64Bits) : exactEqual x y = exactEqual y x := by
  simp only [exactEqual, decide_eq_decide]
  constructor
  · rintro ⟨hx, hy, hxy⟩
    exact ⟨hy, hx, hxy.symm⟩
  · rintro ⟨hy, hx, hyx⟩
    exact ⟨hx, hy, hyx.symm⟩

theorem tolerantEqual_symmetric (lowerBound : Nat → Nat) (x y : Float64Bits) :
    tolerantEqual lowerBound x y = tolerantEqual lowerBound y x := by
  simp only [tolerantEqual, exactEqual_symmetric x y]
  congr 1
  simp only [decide_eq_decide, Nat.min_comm (magnitude x) (magnitude y),
    Nat.max_comm (magnitude x) (magnitude y)]
  constructor
  · rintro ⟨hnx, hny, hix, hiy, hs, hb⟩
    exact ⟨hny, hnx, hiy, hix, hs.symm, hb⟩
  · rintro ⟨hny, hnx, hiy, hix, hs, hb⟩
    exact ⟨hnx, hny, hix, hiy, hs.symm, hb⟩

theorem rawLess_asymmetric (x y : Float64Bits) :
    ¬ (rawLess x y = true ∧ rawLess y x = true) := by
  rintro ⟨hxy, hyx⟩
  have hxy' := of_decide_eq_true hxy
  have hyx' := of_decide_eq_true hyx
  exact Int.lt_asymm hxy'.2.2 hyx'.2.2

theorem compareFloat_swap (lowerBound : Nat → Nat) (x y : Float64Bits) :
    compareFloat lowerBound y x = (compareFloat lowerBound x y).swap := by
  unfold compareFloat
  rw [tolerantEqual_symmetric lowerBound y x]
  exact relationOf_swap _ _ _ (rawLess_asymmetric x y)

theorem float_less_equal (lowerBound : Nat → Nat) (x y : Float64Bits) :
    (compareFloat lowerBound x y).lessEqualBit =
      ((compareFloat lowerBound x y).lessBit || (compareFloat lowerBound x y).equalBit) :=
  less_equal_body _

theorem float_greater_equal (lowerBound : Nat → Nat) (x y : Float64Bits) :
    (compareFloat lowerBound x y).greaterEqualBit =
      (compareFloat lowerBound y x).lessEqualBit := by
  rw [compareFloat_swap lowerBound x y]
  exact greater_equal_body _

theorem float_unequal (lowerBound : Nat → Nat) (x y : Float64Bits) :
    (compareFloat lowerBound x y).unequalBit =
      lessBindOne (compareFloat lowerBound x y).equalBit := unequal_body _

theorem tolerantEqual_self (lowerBound : Nat → Nat) (x : Float64Bits) :
    tolerantEqual lowerBound x x = !isNaN x := by
  cases h : isNaN x <;> simp [tolerantEqual, exactEqual, h]

theorem compareFloat_self (lowerBound : Nat → Nat) (x : Float64Bits) :
    compareFloat lowerBound x x = if isNaN x then .unordered else .equal := by
  cases h : isNaN x <;>
    simp [compareFloat, relationOf, tolerantEqual_self, rawLess, h]

/-- NumPy NaN classification is `unequal reflex`, including every NaN payload. -/
theorem float_isnan (lowerBound : Nat → Nat) (x : Float64Bits) :
    isNaN x = (compareFloat lowerBound x x).unequalBit := by
  rw [compareFloat_self]
  cases isNaN x <;> rfl

@[simp] theorem magnitude_zero : magnitude positiveZero = 0 := by decide
@[simp] theorem orderKey_zero : orderKey positiveZero = 0 := by decide
@[simp] theorem isNaN_zero : isNaN positiveZero = false := by decide

theorem orderKey_eq_zero (x : Float64Bits) : orderKey x = 0 ↔ magnitude x = 0 := by
  cases h : signBit x with
  | false =>
    simp only [orderKey, h, Bool.false_eq_true, ite_false]
    exact Int.ofNat_eq_zero
  | true =>
    simp only [orderKey, h, ite_true]
    exact Int.neg_eq_zero.trans Int.ofNat_eq_zero

theorem tolerantEqual_zero (lowerBound : Nat → Nat) (x : Float64Bits) :
    tolerantEqual lowerBound x positiveZero = decide (magnitude x = 0) := by
  by_cases hz : magnitude x = 0
  · have hk : orderKey x = 0 := (orderKey_eq_zero x).mpr hz
    have hn : isNaN x = false := by simp [isNaN, hz, infinityMagnitude]
    simp [tolerantEqual, exactEqual, hk, hn, hz]
  · have hk : orderKey x ≠ 0 := fun h => hz ((orderKey_eq_zero x).mp h)
    simp [tolerantEqual, exactEqual, hk, hz]

/-- NumPy `_float_truth` uses the sign-cleared magnitude, including for NaNs. -/
def numpyLogicalNot (x : Float64Bits) : Bool := !decide (magnitude x ≠ 0)

/-- `equal bind 0` is exact zero testing despite the tolerance fallback. -/
theorem float_logical_not (lowerBound : Nat → Nat) (x : Float64Bits) :
    numpyLogicalNot x = (compareFloat lowerBound x positiveZero).equalBit := by
  rw [compareFloat, relationOf_equal, tolerantEqual_zero]
  by_cases hz : magnitude x = 0 <;> simp [numpyLogicalNot, hz]

def compareInt (x y : Int) : Relation :=
  relationOf (decide (x = y)) (decide (x < y)) (decide (y < x))

theorem compareInt_swap (x y : Int) : compareInt y x = (compareInt x y).swap := by
  have h : ¬ (decide (x < y) = true ∧ decide (y < x) = true) := by
    rintro ⟨hxy, hyx⟩
    exact Int.lt_asymm (of_decide_eq_true hxy) (of_decide_eq_true hyx)
  simpa [compareInt, eq_comm] using relationOf_swap (decide (x = y)) _ _ h

theorem int_predicate_bodies (x y : Int) :
    (compareInt x y).lessEqualBit = ((compareInt x y).lessBit || (compareInt x y).equalBit) ∧
    (compareInt x y).greaterEqualBit = (compareInt y x).lessEqualBit ∧
    (compareInt x y).unequalBit = lessBindOne (compareInt x y).equalBit := by
  refine ⟨less_equal_body _, ?_, unequal_body _⟩
  rw [compareInt_swap x y]
  exact greater_equal_body _

theorem int_isnan (x : Int) : false = (compareInt x x).unequalBit := by
  simp [compareInt, relationOf, Relation.unequalBit]

theorem int_logical_not (x : Int) :
    (!decide (x ≠ 0)) = (compareInt x 0).equalBit := by
  rw [compareInt, relationOf_equal]
  simp

def compareBool (x y : Bool) : Relation := compareInt (bitInt x) (bitInt y)

theorem bool_predicate_bodies (x y : Bool) :
    (compareBool x y).lessEqualBit = ((compareBool x y).lessBit || (compareBool x y).equalBit) ∧
    (compareBool x y).greaterEqualBit = (compareBool y x).lessEqualBit ∧
    (compareBool x y).unequalBit = lessBindOne (compareBool x y).equalBit :=
  int_predicate_bodies _ _

theorem bool_isnan (x : Bool) : false = (compareBool x x).unequalBit := int_isnan _

theorem bool_logical_not (x : Bool) :
    (!x) = (compareBool x false).equalBit := by cases x <;> decide

#print axioms float_less_equal
#print axioms float_greater_equal
#print axioms float_unequal
#print axioms float_isnan
#print axioms float_logical_not
#print axioms tolerantEqual_zero
#print axioms orderKey_eq_zero
#print axioms int_predicate_bodies
#print axioms int_isnan
#print axioms int_logical_not
#print axioms bool_predicate_bodies
#print axioms bool_isnan
#print axioms bool_logical_not

end ComparisonBodies
