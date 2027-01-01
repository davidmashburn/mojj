import InfinityLaw

/-!
Scalar equality from tolerant `less`, positive infinity and the bit zero.

The source-shaped comparison below is `InfinityLaw.sourceCompare`, including
the NaN, exact-bit and signed-zero dispatch. `ComparisonBodies` models the
remaining tolerance calculation with an arbitrary nonnegative rounded bound.
The law needs no transitivity of tolerant equality and no numerical assumption
on that bound beyond nonnegativity. Mojo refinement, hardware exception
behavior, noun agreement and coercion remain outside this model.
-/
namespace EqualityFromLess

open ComparisonBodies

abbrev Bits := BitVec 64
abbrev sourceCompare := InfinityLaw.sourceCompare
abbrev posInf := InfinityLaw.positiveInfinity
abbrev negInf := InfinityLaw.negativeInfinity

def ordered (bound : Nat → Nat) (x : Bits) : Bool :=
  (sourceCompare bound x posInf).lessBit ||
    (sourceCompare bound positiveZero x).lessBit

def same (bound : Nat → Nat) (x y : Bits) : Bool :=
  !((sourceCompare bound x y).lessBit || (sourceCompare bound y x).lessBit) &&
    (ordered bound x && ordered bound y)

/-- The core Boolean law for a four-way comparison and its reversed value. -/
theorem relation_law (r : Relation) (ox oy : Bool)
    (hu : (r = .unordered) ↔ (ox && oy) = false) :
    r.equalBit = (!(r.lessBit || r.swap.lessBit) && (ox && oy)) := by
  cases r <;> cases ox <;> cases oy <;>
    simp_all [Relation.equalBit, Relation.lessBit, Relation.swap]

theorem source_swap (bound : Nat → Nat) (x y : Bits) :
    sourceCompare bound y x = (sourceCompare bound x y).swap := by
  have heq : (y == x) = (x == y) := by
    by_cases h : x = y
    · subst y
      rfl
    · have hr : y ≠ x := Ne.symm h
      rw [beq_eq_false_iff_ne.mpr h, beq_eq_false_iff_ne.mpr hr]
  cases hnx : isNaN x <;> cases hny : isNaN y <;>
    cases hxy : (x == y) <;>
    cases hzx : (magnitude x == 0) <;> cases hzy : (magnitude y == 0) <;>
    simp [sourceCompare, InfinityLaw.sourceCompare, heq, hnx, hny, hxy, hzx, hzy,
      compareFloat_swap bound x y, Relation.swap] <;>
    cases signBit x <;> cases signBit y <;> rfl

theorem compareFloat_unordered (bound : Nat → Nat) (x y : Bits) :
    compareFloat bound x y = .unordered ↔ (isNaN x || isNaN y) = true := by
  cases hnx : isNaN x <;> cases hny : isNaN y
  · by_cases hkey : orderKey x = orderKey y
    · simp [compareFloat, tolerantEqual, exactEqual, hnx, hny, hkey, relationOf]
    · have hlt : orderKey x < orderKey y ∨ orderKey y < orderKey x := by omega
      rcases hlt with hlt | hgt
      · cases ht : tolerantEqual bound x y <;>
          simp [compareFloat, ht, rawLess, hnx, hny, hlt, relationOf]
      · cases ht : tolerantEqual bound x y <;>
          simp [compareFloat, ht, rawLess, hnx, hny, hgt, relationOf] <;>
          split <;> decide
  · simp [compareFloat, tolerantEqual, exactEqual, rawLess, hnx, hny, relationOf]
  · simp [compareFloat, tolerantEqual, exactEqual, rawLess, hnx, hny, relationOf]
  · simp [compareFloat, tolerantEqual, exactEqual, rawLess, hnx, hny, relationOf]

theorem source_unordered (bound : Nat → Nat) (x y : Bits) :
    sourceCompare bound x y = .unordered ↔ (isNaN x || isNaN y) = true := by
  cases hnx : isNaN x <;> cases hny : isNaN y <;>
    cases hxy : (x == y) <;>
    cases hzx : (magnitude x == 0) <;> cases hzy : (magnitude y == 0) <;>
    simp [sourceCompare, InfinityLaw.sourceCompare, hnx, hny, hxy, hzx, hzy,
      compareFloat_unordered] <;>
    cases signBit x <;> cases signBit y <;> decide

theorem relationOf_less (eq lt gt : Bool) :
    (relationOf eq lt gt).lessBit = (!eq && lt) := by
  cases eq <;> cases lt <;> cases gt <;> rfl

@[simp] theorem infinity_nonzero : infinityMagnitude ≠ 0 := by decide

theorem less_positive (bound : Nat → Nat) (x : Bits) :
    (sourceCompare bound x posInf).lessBit =
      decide (isNaN x = false ∧ orderKey x < Int.ofNat infinityMagnitude) := by
  cases hn : isNaN x
  · by_cases hx : x = posInf
    · subst x
      simp [sourceCompare, InfinityLaw.sourceCompare, Relation.lessBit]
    · have hb : (x == posInf) = false := beq_eq_false_iff_ne.mpr hx
      have hp : InfinityLaw.nativePositive x = false := by
        rw [← InfinityLaw.bit_positive x]
        exact hb
      by_cases hz : magnitude x = 0
      · have hk := (orderKey_eq_zero x).mpr hz
        simp [sourceCompare, InfinityLaw.sourceCompare, hn, hb, hz, hk,
          Relation.lessBit, infinityMagnitude]
      · simp [sourceCompare, InfinityLaw.sourceCompare, hn, hb, hz,
          compareFloat, relationOf_less, InfinityLaw.tolerant_positive,
          hp, rawLess]
  · simp [sourceCompare, InfinityLaw.sourceCompare, hn, Relation.lessBit]

theorem negative_less (bound : Nat → Nat) (x : Bits) :
    (sourceCompare bound negInf x).lessBit =
      decide (isNaN x = false ∧ -Int.ofNat infinityMagnitude < orderKey x) := by
  cases hn : isNaN x
  · by_cases hx : x = negInf
    · subst x
      simp [sourceCompare, InfinityLaw.sourceCompare, Relation.lessBit]
    · have hb : (negInf == x) = false := beq_eq_false_iff_ne.mpr (Ne.symm hx)
      have hp : InfinityLaw.nativeNegative x = false := by
        rw [← InfinityLaw.bit_negative x]
        exact beq_eq_false_iff_ne.mpr hx
      by_cases hz : magnitude x = 0
      · have hk := (orderKey_eq_zero x).mpr hz
        simp [sourceCompare, InfinityLaw.sourceCompare, hn, hb, hz, hk,
          Relation.lessBit, infinityMagnitude]
      · simp [sourceCompare, InfinityLaw.sourceCompare, hn, hb, hz,
          compareFloat, relationOf_less, tolerantEqual_symmetric bound negInf x,
          InfinityLaw.tolerant_negative, hp, rawLess]
  · simp [sourceCompare, InfinityLaw.sourceCompare, hn, Relation.lessBit]

theorem zero_less (bound : Nat → Nat) (x : Bits) :
    (sourceCompare bound positiveZero x).lessBit =
      decide (isNaN x = false ∧ 0 < orderKey x) := by
  have hnz : isNaN positiveZero = false := by decide
  have hmz : magnitude positiveZero = 0 := by decide
  cases hn : isNaN x
  · by_cases hz : magnitude x = 0
    · have hk := (orderKey_eq_zero x).mpr hz
      simp [sourceCompare, InfinityLaw.sourceCompare, hnz, hmz, hn, hz, hk,
        Relation.lessBit]
    · have hx : positiveZero ≠ x := by
        intro h
        apply hz
        rw [← h]
        rfl
      have hb : (positiveZero == x) = false := beq_eq_false_iff_ne.mpr hx
      cases hs : signBit x
      · have hk : 0 < orderKey x := by simp [orderKey, hs]; omega
        simp [sourceCompare, InfinityLaw.sourceCompare, hnz, hmz, hn, hb, hz, hs, hk,
          Relation.lessBit]
      · have hk : ¬0 < orderKey x := by simp [orderKey, hs]
        simp [sourceCompare, InfinityLaw.sourceCompare, hnz, hmz, hn, hb, hz, hs, hk,
          Relation.lessBit]
  · simp [sourceCompare, InfinityLaw.sourceCompare, hn, Relation.lessBit]

/-- Positive infinity and zero recognize every number, including both infinities. -/
theorem ordered_law (bound : Nat → Nat) (x : Bits) :
    ordered bound x = !isNaN x := by
  rw [ordered, less_positive, zero_less]
  cases hn : isNaN x
  · have hi : (0 : Int) < Int.ofNat infinityMagnitude := by decide
    have h : orderKey x < Int.ofNat infinityMagnitude ∨
        0 < orderKey x := by omega
    simpa using h
  · simp

/-- Tolerant equality is derived from `less`, without using equality in the recipe. -/
theorem float_law (bound : Nat → Nat) (x y : Bits) :
    same bound x y = (sourceCompare bound x y).equalBit := by
  have hu : (sourceCompare bound x y = .unordered) ↔
      (ordered bound x && ordered bound y) = false := by
    rw [source_unordered, ordered_law, ordered_law]
    cases isNaN x <;> cases isNaN y <;> decide
  rw [same, source_swap bound x y]
  exact (relation_law _ _ _ hu).symm

/- The source compares two integers exactly. When only one atom is Float64,
   a common widening function supplies the integer's Float64 encoding. Its
   result need only be non-NaN for this law. No injectivity, exact conversion,
   or agreement between integer and Float64 equality is assumed. The explicit
   infinity cases model the source's pre-conversion Int/Float64 shortcuts.
   `Int` is unbounded here, so the result also applies to the Int64 subset.

   Literal `0` has Bool dtype. Against an integer it becomes integer zero
   via `_numeric_int`. Against a Float64 it becomes positive zero via
   `as_float`. This fixed bit never needs the general integer conversion. -/
inductive Scalar where
  | integer (value : Int)
  | float (bits : Bits)
  deriving DecidableEq, Repr

def scalarNaN : Scalar → Bool
  | .integer _ => false
  | .float bits => isNaN bits

def compareScalar (bound : Nat → Nat) (widen : Int → Bits) : Scalar → Scalar → Relation
  | .integer x, .integer y => compareInt x y
  | .float x, .float y => sourceCompare bound x y
  | .integer x, .float y =>
    if y == posInf then .less else if y == negInf then .greater
    else sourceCompare bound (widen x) y
  | .float x, .integer y =>
    if x == posInf then .greater else if x == negInf then .less
    else sourceCompare bound x (widen y)

def zeroAgainst : Scalar → Scalar
  | .integer _ => .integer 0
  | .float _ => .float positiveZero

def scalarOrdered (bound : Nat → Nat) (widen : Int → Bits) (x : Scalar) : Bool :=
  (compareScalar bound widen x (.float posInf)).lessBit ||
    (compareScalar bound widen (zeroAgainst x) x).lessBit

def scalarSame (bound : Nat → Nat) (widen : Int → Bits) (x y : Scalar) : Bool :=
  !((compareScalar bound widen x y).lessBit ||
    (compareScalar bound widen y x).lessBit) &&
    (scalarOrdered bound widen x && scalarOrdered bound widen y)

theorem scalar_swap (bound : Nat → Nat) (widen : Int → Bits) (x y : Scalar) :
    compareScalar bound widen y x = (compareScalar bound widen x y).swap := by
  cases x with
  | integer x =>
    cases y with
    | integer y => exact compareInt_swap x y
    | float y =>
      cases hp : (y == posInf) <;> cases hn : (y == negInf) <;>
        simp [compareScalar, hp, hn, source_swap bound (widen x) y, Relation.swap]
  | float x =>
    cases y with
    | integer y =>
      cases hp : (x == posInf) <;> cases hn : (x == negInf) <;>
        simp [compareScalar, hp, hn, source_swap bound x (widen y), Relation.swap]
    | float y => exact source_swap bound x y

theorem int_ordered (x y : Int) : compareInt x y ≠ .unordered := by
  by_cases he : x = y
  · simp [compareInt, relationOf, he]
  · have h : x < y ∨ y < x := by omega
    rcases h with h | h
    · simp [compareInt, relationOf, he, h]
    · simp [compareInt, relationOf, he, h] <;> split <;> decide

theorem scalar_unordered (bound : Nat → Nat) (widen : Int → Bits)
    (hn : ∀ n, isNaN (widen n) = false) (x y : Scalar) :
    compareScalar bound widen x y = .unordered ↔ (scalarNaN x || scalarNaN y) = true := by
  cases x with
  | integer x =>
    cases y with
    | integer y => simp [compareScalar, scalarNaN, int_ordered]
    | float y =>
      cases hp : (y == posInf)
      · cases hm : (y == negInf)
        · simp [compareScalar, hp, hm, source_unordered, hn, scalarNaN]
        · have he : y = negInf := beq_iff_eq.mp hm
          subst y
          simp [compareScalar, scalarNaN, hp]
      · have he : y = posInf := beq_iff_eq.mp hp
        subst y
        simp [compareScalar, scalarNaN]
  | float x =>
    cases y with
    | integer y =>
      cases hp : (x == posInf)
      · cases hm : (x == negInf)
        · simp [compareScalar, hp, hm, source_unordered, hn, scalarNaN]
        · have he : x = negInf := beq_iff_eq.mp hm
          subst x
          simp [compareScalar, scalarNaN, hp]
      · have he : x = posInf := beq_iff_eq.mp hp
        subst x
        simp [compareScalar, scalarNaN]
    | float y => exact source_unordered bound x y

theorem scalar_ordered_law (bound : Nat → Nat) (widen : Int → Bits) (x : Scalar) :
    scalarOrdered bound widen x = !scalarNaN x := by
  cases x with
  | integer _ => rfl
  | float x => exact ordered_law bound x

/-- The two-infinity spelling still recognized by the compiler gives the same guard. -/
theorem two_bounds (bound : Nat → Nat) (widen : Int → Bits) (x : Scalar) :
    ((compareScalar bound widen x (.float posInf)).lessBit ||
      (compareScalar bound widen (.float negInf) x).lessBit) =
        scalarOrdered bound widen x := by
  rw [scalar_ordered_law]
  cases x with
  | integer _ => rfl
  | float x =>
    change ((sourceCompare bound x posInf).lessBit ||
      (sourceCompare bound negInf x).lessBit) = !isNaN x
    rw [less_positive, negative_less]
    cases hn : isNaN x
    · have hi : (0 : Int) < Int.ofNat infinityMagnitude := by decide
      have h : orderKey x < Int.ofNat infinityMagnitude ∨
          -Int.ofNat infinityMagnitude < orderKey x := by omega
      simpa using h
    · simp

/-- Includes exact integer pairs and tolerant mixed integer/Float64 pairs. -/
theorem scalar_law (bound : Nat → Nat) (widen : Int → Bits)
    (hn : ∀ n, isNaN (widen n) = false) (x y : Scalar) :
    scalarSame bound widen x y = (compareScalar bound widen x y).equalBit := by
  have hu : (compareScalar bound widen x y = .unordered) ↔
      (scalarOrdered bound widen x && scalarOrdered bound widen y) = false := by
    rw [scalar_unordered bound widen hn, scalar_ordered_law, scalar_ordered_law]
    cases scalarNaN x <;> cases scalarNaN y <;> decide
  rw [scalarSame, scalar_swap bound widen x y]
  exact (relation_law _ _ _ hu).symm

/-- Pointwise lifting assumes an already validated shared shape and dtype path. -/
theorem list_law (bound : Nat → Nat) (widen : Int → Bits)
    (hn : ∀ n, isNaN (widen n) = false) (pairs : List (Scalar × Scalar)) :
    pairs.map (fun (x, y) => scalarSame bound widen x y) =
      pairs.map (fun (x, y) => (compareScalar bound widen x y).equalBit) := by
  apply congrArg (fun f => pairs.map f)
  funext (x, y)
  exact scalar_law bound widen hn x y

theorem reflexive_law (bound : Nat → Nat) (x : Bits) :
    same bound x x = !isNaN x := by
  rw [float_law]
  cases hn : isNaN x <;>
    simp [sourceCompare, InfinityLaw.sourceCompare, hn, Relation.equalBit]

/-- Kernel reduction of selected edge cases, still for every tolerance bound. -/
theorem boundary_examples (bound : Nat → Nat) :
    same bound 0x0000000000000000 0x8000000000000000 = true ∧
    same bound 0x0000000000000000 0x0000000000000001 = false ∧
    same bound 0x8000000000000001 0x8000000000000000 = false ∧
    same bound posInf posInf = true ∧
    same bound negInf negInf = true ∧
    same bound posInf negInf = false ∧
    same bound 0x7ff0000000000001 0 = false ∧
    same bound 0xfff80000000000ab 0xfff80000000000ab = false := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

/-- Omitting the ordered guard really changes the result for a signaling NaN. -/
theorem guard_is_needed (bound : Nat → Nat) :
    let n : Bits := 0x7ff0000000000001
    !((sourceCompare bound n n).lessBit || (sourceCompare bound n n).lessBit) = true ∧
      (sourceCompare bound n n).equalBit = false := by
  exact ⟨rfl, rfl⟩

end EqualityFromLess

#print axioms EqualityFromLess.relation_law
#print axioms EqualityFromLess.source_swap
#print axioms EqualityFromLess.compareFloat_unordered
#print axioms EqualityFromLess.source_unordered
#print axioms EqualityFromLess.less_positive
#print axioms EqualityFromLess.negative_less
#print axioms EqualityFromLess.zero_less
#print axioms EqualityFromLess.ordered_law
#print axioms EqualityFromLess.float_law
#print axioms EqualityFromLess.scalar_swap
#print axioms EqualityFromLess.scalar_unordered
#print axioms EqualityFromLess.scalar_ordered_law
#print axioms EqualityFromLess.two_bounds
#print axioms EqualityFromLess.scalar_law
#print axioms EqualityFromLess.list_law
#print axioms EqualityFromLess.reflexive_law
#print axioms EqualityFromLess.boundary_examples
#print axioms EqualityFromLess.guard_is_needed
