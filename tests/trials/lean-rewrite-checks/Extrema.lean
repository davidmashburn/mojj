import Init

/-! The binary64 bit model of NumPy-style elementwise minimum and maximum.
Sign reversal is a single sign-bit flip. For numbers, magnitudes order
positive values and reverse-order negative values. Both zeros compare equal.
NaN selection precedes every numeric comparison. -/
namespace Extrema

abbrev Bits := BitVec 64

def sign (a : Bits) := a.msb
def magnitude (a : Bits) := a &&& 0x7fffffffffffffff
def nan (a : Bits) := decide (magnitude a > 0x7ff0000000000000)
def quiet (a : Bits) := a ||| 0x0008000000000000
def flip (a : Bits) := a ^^^ 0x8000000000000000

def less (a b : Bits) : Bool :=
  if magnitude a == 0 && magnitude b == 0 then false
  else if sign a != sign b then sign a
  else if sign a then decide (magnitude b < magnitude a)
  else decide (magnitude a < magnitude b)

def minimumBits (a b : Bits) :=
  if nan a then quiet a
  else if nan b then quiet b
  else if less a b then a
  else if less b a then b
  else if sign b then b else a

-- The original independent maximum, including its positive-zero tie rule.
def maximumBits (a b : Bits) :=
  if nan a then quiet a
  else if nan b then quiet b
  else if less b a then a
  else if less a b then b
  else if sign b then a else b

theorem flip_twice (a : Bits) : flip (flip a) = a := by
  simp [flip, BitVec.xor_assoc]

theorem sign_flip (a : Bits) : sign (flip a) = !sign a := by
  unfold sign flip
  rw [BitVec.msb_xor]
  change (a.msb ^^ true) = !a.msb
  simp

theorem magnitude_flip (a : Bits) : magnitude (flip a) = magnitude a := by
  change (a ^^^ 0x8000000000000000) &&& ~~~(0x8000000000000000 : Bits) =
    a &&& ~~~(0x8000000000000000 : Bits)
  ext i h
  simp only [BitVec.getElem_and, BitVec.getElem_xor, BitVec.getElem_not]
  cases (0x8000000000000000 : Bits)[i] <;> simp

theorem flip_quiet (a : Bits) : flip (quiet (flip a)) = quiet a := by
  have disjoint : (0x8000000000000000 : Bits) &&& 0x0008000000000000 = 0 := by decide
  ext i h
  have separate := congrArg (fun (x : Bits) => x[i]) disjoint
  simp only [BitVec.getElem_and] at separate
  simp only [flip, quiet, BitVec.getElem_xor, BitVec.getElem_or]
  cases hs : (0x8000000000000000 : Bits)[i] <;>
    cases hq : (0x0008000000000000 : Bits)[i] <;> simp_all

theorem reverse_order (a b : Bits) : less (flip a) (flip b) = less b a := by
  simp only [less, magnitude_flip, sign_flip]
  cases sign a <;> cases sign b <;> simp [Bool.and_comm]

theorem maximum_from_minimum (a b : Bits) :
    maximumBits a b = flip (minimumBits (flip a) (flip b)) := by
  have nan_flip (x : Bits) : nan (flip x) = nan x := by simp [nan, magnitude_flip]
  simp only [maximumBits, minimumBits, nan_flip, reverse_order, sign_flip]
  cases nan a <;> cases nan b <;> simp [flip_quiet]
  cases less b a <;> cases less a b <;> cases sign b <;> simp [flip_twice]

end Extrema

#print axioms Extrema.maximum_from_minimum

namespace Extrema

/-! The ordered list is the sequence `values[start + i * inner]` from
`_Extremum.lane` in `src/mojj/numpy_extrema.mojo`. `none` represents the
empty-selected-extent rejection by `_reduce_without_identity`; these
definitions do not model dtype, shape, axis validation, or memory access.
Every list element is an arbitrary binary64 encoding, including NaNs. -/

def positiveInfinity : Bits := 0x7ff0000000000000
def negativeInfinity : Bits := 0xfff0000000000000

theorem nan_flip (a : Bits) : nan (flip a) = nan a := by
  simp [nan, magnitude_flip]

theorem flip_maximum (a b : Bits) :
    flip (maximumBits a b) = minimumBits (flip a) (flip b) := by
  rw [maximum_from_minimum, flip_twice]

-- The propagating loop returns immediately at its first NaN.
def scan (op : Bits → Bits → Bits) (result : Bits) : List Bits → Bits
  | [] => result
  | value :: rest =>
    if nan value then quiet value else scan op (op result value) rest

-- The wrapper rejects empty lanes; the lane preserves every singleton bit.
def reduction (op : Bits → Bits → Bits) (seed : Bits) : List Bits → Option Bits
  | [] => none
  | [value] => some value
  | first :: second :: rest => some (scan op seed (first :: second :: rest))

def minimumReduction := reduction minimumBits positiveInfinity
def maximumReduction := reduction maximumBits negativeInfinity

theorem reduction_empty (op : Bits → Bits → Bits) (seed : Bits) :
    reduction op seed [] = none := rfl

theorem reduction_singleton (op : Bits → Bits → Bits) (seed value : Bits) :
    reduction op seed [value] = some value := rfl

theorem scan_first_nan (op : Bits → Bits → Bits) (result first : Bits)
    (before after : List Bits) (clear : ∀ value ∈ before, nan value = false)
    (isNaN : nan first = true) :
    scan op result (before ++ first :: after) = quiet first := by
  induction before generalizing result with
  | nil => simp [scan, isNaN]
  | cons value rest ih =>
    have head := clear value (by simp)
    simp only [List.cons_append, scan, head, Bool.false_eq_true, ↓reduceIte]
    apply ih
    intro value member
    exact clear value (by simp [member])

theorem scan_from_minimum (result : Bits) (values : List Bits) :
    scan maximumBits result values =
      flip (scan minimumBits (flip result) (values.map flip)) := by
  induction values generalizing result with
  | nil => simp [scan, flip_twice]
  | cons value rest ih =>
    simp only [List.map_cons, scan, nan_flip]
    cases h : nan value
    · simpa only [h, Bool.false_eq_true, ↓reduceIte, flip_maximum] using
        ih (maximumBits result value)
    · simpa only [h, ↓reduceIte] using (flip_quiet value).symm

theorem maximum_reduction_from_minimum (values : List Bits) :
    maximumReduction values = (minimumReduction (values.map flip)).map flip := by
  cases values with
  | nil => rfl
  | cons first rest =>
    cases rest with
    | nil => simp [maximumReduction, minimumReduction, reduction, flip_twice]
    | cons second rest =>
      simp only [maximumReduction, minimumReduction, reduction, List.map_cons,
        Option.map_some]
      rw [scan_from_minimum]
      rfl

-- NaN-skipping scans retain the first NaN until a numeric value is found.
def rememberFirst (first : Option Bits) (value : Bits) : Option Bits :=
  match first with
  | none => some value
  | some earlier => some earlier

def skipScan (op : Bits → Bits → Bits) (result : Bits)
    (sawValue : Bool) (firstNaN : Option Bits) : List Bits → Option Bits
  | [] => if sawValue then some result else firstNaN.map quiet
  | value :: rest =>
    if nan value then skipScan op result sawValue (rememberFirst firstNaN value) rest
    else skipScan op (op result value) true firstNaN rest

def skipReduction (op : Bits → Bits → Bits) (seed : Bits) : List Bits → Option Bits
  | [] => none
  | [value] => some value
  | first :: second :: rest =>
    skipScan op seed false none (first :: second :: rest)

def nanminimumReduction := skipReduction minimumBits positiveInfinity
def nanmaximumReduction := skipReduction maximumBits negativeInfinity

theorem skipReduction_empty (op : Bits → Bits → Bits) (seed : Bits) :
    skipReduction op seed [] = none := rfl

theorem skipReduction_singleton (op : Bits → Bits → Bits) (seed value : Bits) :
    skipReduction op seed [value] = some value := rfl

theorem skipScan_all_nan (op : Bits → Bits → Bits) (result first : Bits)
    (values : List Bits) (allNaN : ∀ value ∈ values, nan value = true) :
    skipScan op result false (some first) values = some (quiet first) := by
  induction values with
  | nil => rfl
  | cons value rest ih =>
    have head := allNaN value (by simp)
    simp only [skipScan, head, ↓reduceIte, rememberFirst]
    apply ih
    intro value member
    exact allNaN value (by simp [member])

-- The singleton case above deliberately does not quiet signaling NaNs.
theorem skipReduction_all_nan (op : Bits → Bits → Bits)
    (seed first second : Bits) (rest : List Bits) (isNaN : nan first = true)
    (allNaN : ∀ value ∈ second :: rest, nan value = true) :
    skipReduction op seed (first :: second :: rest) = some (quiet first) := by
  change skipScan op seed false none (first :: second :: rest) = _
  simp only [skipScan, isNaN, ↓reduceIte, rememberFirst]
  exact skipScan_all_nan op seed first (second :: rest) allNaN

theorem rememberFirst_flip (first : Option Bits) (value : Bits) :
    rememberFirst (first.map flip) (flip value) =
      (rememberFirst first value).map flip := by
  cases first <;> rfl

theorem skipScan_from_minimum (result : Bits) (sawValue : Bool)
    (firstNaN : Option Bits) (values : List Bits) :
    skipScan maximumBits result sawValue firstNaN values =
      (skipScan minimumBits (flip result) sawValue (firstNaN.map flip)
        (values.map flip)).map flip := by
  induction values generalizing result sawValue firstNaN with
  | nil =>
    cases sawValue <;> cases firstNaN <;>
      simp [skipScan, flip_quiet, flip_twice]
  | cons value rest ih =>
    simp only [List.map_cons, skipScan, nan_flip]
    cases h : nan value
    · simpa only [h, Bool.false_eq_true, ↓reduceIte, flip_maximum] using
        ih (maximumBits result value) true firstNaN
    · simpa only [h, ↓reduceIte, rememberFirst_flip] using
        ih result sawValue (rememberFirst firstNaN value)

theorem nanmaximum_reduction_from_nanminimum (values : List Bits) :
    nanmaximumReduction values =
      (nanminimumReduction (values.map flip)).map flip := by
  cases values with
  | nil => rfl
  | cons first rest =>
    cases rest with
    | nil => simp [nanmaximumReduction, nanminimumReduction, skipReduction, flip_twice]
    | cons second rest =>
      simp only [nanmaximumReduction, nanminimumReduction, skipReduction,
        List.map_cons]
      rw [skipScan_from_minimum]
      rfl

end Extrema

#print axioms Extrema.maximum_reduction_from_minimum
#print axioms Extrema.nanmaximum_reduction_from_nanminimum
#print axioms Extrema.scan_first_nan
#print axioms Extrema.skipReduction_all_nan
