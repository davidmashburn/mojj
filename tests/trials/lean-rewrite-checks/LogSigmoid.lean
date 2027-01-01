import Init

/-!
Conditional, standalone binary64 model for the Float64-only phrase

  negativePart is numpy.minimum bind (negate 0.0)
  correction is numpy.log1p of numpy.exp of numpy.negative of numpy.absolute
  logSigmoid is negativePart minus correction

and LogExpit.apply in src/mojj/scipy_special.mojo.

F64 includes both zeros and both infinities. NaNs use the native path.
Minimum follows _minimum_float64 in numpy_arrays.mojo. Units decode a
finite magnitude in multiples of 2^-1074. Addition rounds once, with
opposite infinities represented by none. The proof only needs rounding
to leave a representable finite magnitude unchanged.

Both paths call the same exp and log1p. We assume their output ranges,
without specifying accuracy. Source correspondence, actual libm, exception
flags, validation and traversal remain outside the model.
-/
namespace LogSigmoid

def infinityCode : Nat := 0x7ff0000000000000
abbrev Magnitude := Fin (infinityCode + 1)

structure F64 where
  negative : Bool
  magnitude : Magnitude
  deriving DecidableEq

def zeroMagnitude : Magnitude := ⟨0, by decide⟩
def positiveZero : F64 := ⟨false, zeroMagnitude⟩
def negativeZero : F64 := ⟨true, zeroMagnitude⟩
def negative (x : F64) : F64 := ⟨!x.negative, x.magnitude⟩
def absolute (x : F64) : F64 := ⟨false, x.magnitude⟩
abbrev isInfinity (x : F64) : Prop := x.magnitude.val = infinityCode
abbrev isFinite (x : F64) : Prop := x.magnitude.val < infinityCode
def belowZero (x : F64) : Bool := x.negative && decide (x.magnitude.val ≠ 0)

def bits (x : F64) : BitVec 64 :=
  BitVec.ofNat 64 (x.magnitude.val + if x.negative then 0x8000000000000000 else 0)

def less (a b : F64) : Bool :=
  if a.magnitude.val = 0 ∧ b.magnitude.val = 0 then false
  else if a.negative ≠ b.negative then a.negative
  else if a.negative then decide (b.magnitude.val < a.magnitude.val)
  else decide (a.magnitude.val < b.magnitude.val)

def minimum (a b : F64) : F64 :=
  if less a b then a
  else if less b a then b
  else if b.negative then b else a

theorem minimum_negative_zero (x : F64) :
    minimum x negativeZero = if belowZero x then x else negativeZero := by
  cases x with
  | mk s m =>
    cases s <;> by_cases hz : m.val = 0 <;>
      simp [minimum, less, negativeZero, belowZero, zeroMagnitude, hz,
        Nat.pos_of_ne_zero]

-- Only finite magnitudes are fed to units by add; infinity needs no decoding.
def units (m : Magnitude) : Nat :=
  let e := m.val / 2^52
  let f := m.val % 2^52
  if e = 0 then f else (2^52 + f) * 2^(e-1)

theorem units_zero : units zeroMagnitude = 0 := by decide

structure Rounder where
  round : Nat → Magnitude
  exact : ∀ m : Magnitude, m.val < infinityCode → round (units m) = m

-- This is independent of the log-sigmoid expression. Rounding's behavior
-- off the representable grid is deliberately unconstrained.
def addFinite (r : Rounder) (a b : F64) : F64 :=
  let av := units a.magnitude
  let bv := units b.magnitude
  if a.negative = b.negative then ⟨a.negative, r.round (av + bv)⟩
  else if av < bv then ⟨b.negative, r.round (bv - av)⟩
  else ⟨a.negative && decide (av ≠ bv), r.round (av - bv)⟩

def add (r : Rounder) (a b : F64) : Option F64 :=
  if isInfinity a then
    if isInfinity b ∧ a.negative ≠ b.negative then none else some a
  else if isInfinity b then some b
  else some (addFinite r a b)

def subtract (r : Rounder) (a b : F64) : Option F64 := add r a (negative b)

theorem negative_zero_subtract (r : Rounder) (c : F64)
    (nonnegative : c.negative = false) (finite : isFinite c) :
    subtract r negativeZero c = some (negative c) := by
  have notInf : c.magnitude.val ≠ infinityCode := Nat.ne_of_lt finite
  have zeroNotInf : zeroMagnitude.val ≠ infinityCode := by decide
  simp [subtract, add, isInfinity, negative, negativeZero,
    addFinite, nonnegative, notInf, zeroNotInf, units_zero, r.exact c.magnitude finite]

structure Libm where
  exp : F64 → F64
  log1p : F64 → F64

structure LibmRange (m : Libm) : Prop where
  exp_nonpositive : ∀ x : F64, x.negative = true →
    (m.exp x).negative = false ∧ isFinite (m.exp x)
  log1p_nonnegative_finite : ∀ x : F64, x.negative = false → isFinite x →
    (m.log1p x).negative = false ∧ isFinite (m.log1p x)

def correction (m : Libm) (x : F64) : F64 :=
  m.log1p (m.exp (negative (absolute x)))

theorem correction_range (m : Libm) (laws : LibmRange m) (x : F64) :
    (correction m x).negative = false ∧ isFinite (correction m x) := by
  have he := laws.exp_nonpositive (negative (absolute x)) rfl
  exact laws.log1p_nonnegative_finite _ he.1 he.2

def phrase (r : Rounder) (m : Libm) (x : F64) : Option F64 :=
  subtract r (minimum x negativeZero) (correction m x)

-- Directly follows the two branches of LogExpit.apply.
def logExpit (r : Rounder) (m : Libm) (x : F64) : Option F64 :=
  let c := correction m x
  if belowZero x then subtract r x c else some (negative c)

theorem phrase_eq_logExpit (r : Rounder) (m : Libm)
    (laws : LibmRange m) (x : F64) : phrase r m x = logExpit r m x := by
  rw [phrase, minimum_negative_zero]
  have hc := correction_range m laws x
  cases hx : belowZero x
  · simpa [logExpit, hx] using negative_zero_subtract r (correction m x) hc.1 hc.2
  · simp [logExpit, hx]

-- Equality alone would also allow both sides to return none.
theorem shared_result (r : Rounder) (m : Libm)
    (laws : LibmRange m) (x : F64) :
    ∃ y, phrase r m x = some y ∧ logExpit r m x = some y := by
  rw [phrase_eq_logExpit r m laws x]
  obtain ⟨_, finite⟩ := correction_range m laws x
  have h : ¬ isInfinity (negative (correction m x)) := Nat.ne_of_lt finite
  unfold logExpit
  split
  · simp only [subtract, add, h, false_and, ↓reduceIte]
    split <;> exact ⟨_, rfl, rfl⟩
  · exact ⟨_, rfl, rfl⟩

theorem bit_equivalence (r : Rounder) (m : Libm)
    (laws : LibmRange m) (x : F64) :
    (phrase r m x).map bits = (logExpit r m x).map bits := by
  rw [phrase_eq_logExpit r m laws x]

-- When exp underflows, the correction can be +0. Binding +0 changes a bit.
theorem positive_zero_counterexample (r : Rounder) :
    subtract r positiveZero positiveZero = some positiveZero ∧
    subtract r negativeZero positiveZero = some negativeZero ∧
    bits positiveZero ≠ bits negativeZero := by
  have hr := r.exact zeroMagnitude (by decide)
  rw [units_zero] at hr
  have zeroNotInf : zeroMagnitude.val ≠ infinityCode := by decide
  constructor
  · simp [subtract, add, isInfinity, negative, positiveZero, addFinite,
      units_zero, zeroNotInf, hr]
  constructor
  · exact negative_zero_subtract r positiveZero rfl (by decide)
  · decide

structure FloatObservation where
  authoredDescription : String
  shape : List Nat
  laneBits : List (Option (BitVec 64))
  deriving DecidableEq

def observe (authored : String) (shape : List Nat)
    (evaluate : F64 → Option F64) (xs : List F64) : FloatObservation :=
  ⟨authored, shape, xs.map (fun x => (evaluate x).map bits)⟩

-- Suitable for a guarded evaluator substitution whose accepted inputs are
-- Float64 non-NaN lanes, whose shape is retained, and whose authored syntax
-- remains the source of description. The empty lane list is included.
theorem guarded_observables (r : Rounder) (m : Libm) (laws : LibmRange m)
    (authored : String) (shape : List Nat) (xs : List F64) :
    observe authored shape (phrase r m) xs =
      observe authored shape (logExpit r m) xs := by
  have hl : xs.map (fun x => (phrase r m x).map bits) =
      xs.map (fun x => (logExpit r m x).map bits) := by
    apply List.map_congr_left
    intro x _
    exact bit_equivalence r m laws x
  exact congrArg (fun lanes => FloatObservation.mk authored shape lanes) hl

end LogSigmoid

#print axioms LogSigmoid.minimum_negative_zero
#print axioms LogSigmoid.negative_zero_subtract
#print axioms LogSigmoid.correction_range
#print axioms LogSigmoid.phrase_eq_logExpit
#print axioms LogSigmoid.shared_result
#print axioms LogSigmoid.bit_equivalence
#print axioms LogSigmoid.positive_zero_counterexample
#print axioms LogSigmoid.guarded_observables
