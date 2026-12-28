import Init

/-!
Arithmetic model of the four increment policies in `constructive/arrays.sk`.
A finite magnitude has integer part `n` and remainder `r / d`, where
`0 < d` and `r < d`. No rational division is evaluated: multiplying values
and integer answers by the positive denominator gives exact integer specs.

`guard` means at least one half. `sticky` means a nonzero remainder other
than exactly one half. These are the facts supplied by the fractional bits
in the SK algorithm; extracting them from binary64 encodings is outside this
proof. The policy equations themselves are copied from the source.

The result keeps the sign separately, including when its magnitude is zero.
The integer interpretation identifies the two signed zeros. These proofs do
not establish binary64 bit extraction, raw-word updates, SK evaluation,
shape/dtype validation, exceptional inputs, or native floating-point flags.
Only Lean's bundled libraries are used.
-/
namespace Rounding

abbrev Policy := Bool → Bool → Bool → Bool → Bool

def roundTowardZero (_negative _guard _sticky _odd : Bool) : Bool := false

def roundDown (negative guard sticky _odd : Bool) : Bool :=
  negative && (guard || sticky)

def roundUp (negative guard sticky _odd : Bool) : Bool :=
  !negative && (guard || sticky)

def roundEven (_negative guard sticky odd : Bool) : Bool :=
  guard && (sticky || odd)

def guard (r d : Nat) : Bool := decide (d ≤ 2 * r)
def sticky (r d : Nat) : Bool := decide (r ≠ 0 ∧ 2 * r ≠ d)
def odd (n : Nat) : Bool := decide (n % 2 = 1)

theorem guard_iff (r d : Nat) : guard r d = true ↔ d ≤ 2 * r := by
  simp [guard]

theorem sticky_iff (r d : Nat) :
    sticky r d = true ↔ r ≠ 0 ∧ 2 * r ≠ d := by
  simp [sticky]

theorem discarded_nonzero (r d : Nat) (hd : 0 < d) :
    (guard r d || sticky r d) = true ↔ r ≠ 0 := by
  simp [guard, sticky]
  omega

theorem roundDown_decision (negative : Bool) (n r d : Nat) (hd : 0 < d) :
    roundDown negative (guard r d) (sticky r d) (odd n) = true ↔
      negative = true ∧ r ≠ 0 := by
  simp [roundDown, discarded_nonzero r d hd]

theorem roundUp_decision (negative : Bool) (n r d : Nat) (hd : 0 < d) :
    roundUp negative (guard r d) (sticky r d) (odd n) = true ↔
      negative = false ∧ r ≠ 0 := by
  simp [roundUp, discarded_nonzero r d hd]

theorem roundEven_decision (negative : Bool) (n r d : Nat) (hd : 0 < d) :
    roundEven negative (guard r d) (sticky r d) (odd n) = true ↔
      d < 2 * r ∨ (2 * r = d ∧ n % 2 = 1) := by
  simp [roundEven, guard, sticky, odd]
  omega

structure SignedInteger where
  negative : Bool
  magnitude : Nat

def SignedInteger.value (z : SignedInteger) : Int :=
  if z.negative then -(z.magnitude : Int) else z.magnitude

def rounded (policy : Policy) (negative : Bool) (n r d : Nat) : SignedInteger :=
  ⟨negative, n + (policy negative (guard r d) (sticky r d) (odd n)).toNat⟩

def numerator (negative : Bool) (n r d : Nat) : Int :=
  if negative then -((n : Int) * d + r) else (n : Int) * d + r

def FloorSpec (a : Int) (d : Nat) (z : Int) : Prop :=
  z * d ≤ a ∧ a < (z + 1) * d

def CeilSpec (a : Int) (d : Nat) (z : Int) : Prop :=
  (z - 1) * d < a ∧ a ≤ z * d

def TruncSpec (negative : Bool) (a : Int) (d : Nat) (z : Int) : Prop :=
  if negative then CeilSpec a d z ∧ z ≤ 0 else FloorSpec a d z ∧ 0 ≤ z

def NearestSpec (a : Int) (d : Nat) (z : Int) : Prop :=
  ∀ other : Int, (a - z * d).natAbs ≤ (a - other * d).natAbs

theorem rounded_sign (policy : Policy) (negative : Bool) (n r d : Nat) :
    (rounded policy negative n r d).negative = negative := rfl

theorem truncate_value (negative : Bool) (n r d : Nat) :
    (rounded roundTowardZero negative n r d).value =
      if negative then -(n : Int) else n := by
  cases negative <;> rfl

theorem roundDown_spec (negative : Bool) (n r d : Nat)
    (hd : 0 < d) (hr : r < d) :
    FloorSpec (numerator negative n r d) d
      (rounded roundDown negative n r d).value := by
  have decision := roundDown_decision negative n r d hd
  cases hs : negative <;> cases hi : roundDown negative (guard r d) (sticky r d) (odd n) <;>
    simp_all [FloorSpec, numerator, rounded, SignedInteger.value,
      Int.add_mul, Int.neg_mul] <;> omega

theorem roundUp_spec (negative : Bool) (n r d : Nat)
    (hd : 0 < d) (hr : r < d) :
    CeilSpec (numerator negative n r d) d
      (rounded roundUp negative n r d).value := by
  have decision := roundUp_decision negative n r d hd
  cases hs : negative <;> cases hi : roundUp negative (guard r d) (sticky r d) (odd n) <;>
    simp_all [CeilSpec, numerator, rounded, SignedInteger.value,
      Int.add_mul, Int.neg_mul, Int.sub_mul] <;> omega

theorem truncate_spec (negative : Bool) (n r d : Nat)
    (_hd : 0 < d) (hr : r < d) :
    TruncSpec negative (numerator negative n r d) d
      (rounded roundTowardZero negative n r d).value := by
  rw [truncate_value]
  cases negative <;>
    simp [TruncSpec, FloorSpec, CeilSpec, numerator, Int.add_mul,
      Int.neg_mul, Int.sub_mul] <;> omega

-- These two lemmas compare with every integer, including integers beyond
-- the two neighboring candidates. Positivity of the denominator preserves
-- the order of scaled integers.
theorem lower_nearest (n r d : Nat) (half : 2 * r ≤ d) :
    NearestSpec ((n : Int) * d + r) d n := by
  intro other
  have distance : (((n : Int) * d + r) - (n : Int) * d).natAbs = r := by
    have difference : ((n : Int) * d + r) - (n : Int) * d = r := by omega
    rw [difference]
    rfl
  rw [distance]
  by_cases lower : other ≤ (n : Int)
  · have scaled := Int.mul_le_mul_of_nonneg_right lower (Int.natCast_nonneg d)
    have bound := Int.le_natAbs (a := ((n : Int) * d + r) - other * d)
    omega
  · have upper : (n : Int) + 1 ≤ other := by omega
    have scaled := Int.mul_le_mul_of_nonneg_right upper (Int.natCast_nonneg d)
    simp only [Int.add_mul, Int.one_mul] at scaled
    have bound := Int.le_natAbs (a := -(((n : Int) * d + r) - other * d))
    rw [Int.natAbs_neg] at bound
    omega

theorem upper_nearest (n r d : Nat) (hr : r < d) (half : d ≤ 2 * r) :
    NearestSpec ((n : Int) * d + r) d ((n : Int) + 1) := by
  intro other
  simp only [Int.add_mul, Int.one_mul]
  have nonpos : ((n : Int) * d + r) - ((n : Int) + 1) * d ≤ 0 := by
    rw [Int.add_mul]
    omega
  have distance := Int.ofNat_natAbs_of_nonpos nonpos
  rw [Int.add_mul, Int.one_mul] at distance
  by_cases lower : other ≤ (n : Int)
  · have scaled := Int.mul_le_mul_of_nonneg_right lower (Int.natCast_nonneg d)
    have bound := Int.le_natAbs (a := ((n : Int) * d + r) - other * d)
    omega
  · have upper : (n : Int) + 1 ≤ other := by omega
    have scaled := Int.mul_le_mul_of_nonneg_right upper (Int.natCast_nonneg d)
    simp only [Int.add_mul, Int.one_mul] at scaled
    have bound := Int.le_natAbs (a := -(((n : Int) * d + r) - other * d))
    rw [Int.natAbs_neg] at bound
    omega

theorem distance_neg (a z : Int) (d : Nat) :
    (-a - (-z) * d).natAbs = (a - z * d).natAbs := by
  rw [Int.neg_mul]
  have difference : -a - -(z * d) = -(a - z * d) := by omega
  rw [difference, Int.natAbs_neg]

theorem nearest_neg (a z : Int) (d : Nat) (h : NearestSpec a d z) :
    NearestSpec (-a) d (-z) := by
  intro other
  have right := distance_neg a (-other) d
  simp only [Int.neg_neg] at right
  rw [distance_neg, right]
  exact h (-other)

theorem roundEven_nearest (negative : Bool) (n r d : Nat)
    (hd : 0 < d) (hr : r < d) :
    NearestSpec (numerator negative n r d) d
      (rounded roundEven negative n r d).value := by
  have decision := roundEven_decision negative n r d hd
  unfold rounded SignedInteger.value
  cases hi : roundEven negative (guard r d) (sticky r d) (odd n) with
  | false =>
    have half : 2 * r ≤ d := by simp [hi] at decision; omega
    simp only [Bool.toNat_false, Nat.add_zero]
    cases negative
    · exact lower_nearest n r d half
    · exact nearest_neg _ _ d (lower_nearest n r d half)
  | true =>
    have half : d ≤ 2 * r := by simp [hi] at decision; omega
    simp only [Bool.toNat_true, Int.natCast_add, Int.natCast_one]
    cases negative
    · exact upper_nearest n r d hr half
    · exact nearest_neg _ _ d (upper_nearest n r d hr half)

-- An exact midpoint drops sticky, so the retained integer's low bit alone
-- selects which of the two equally close answers has even parity.
theorem roundEven_tie_decision (negative : Bool) (n r d : Nat)
    (half : 2 * r = d) :
    roundEven negative (guard r d) (sticky r d) (odd n) = odd n := by
  simp [roundEven, guard, sticky, half]

theorem roundEven_tie_magnitude_even (negative : Bool) (n r d : Nat)
    (half : 2 * r = d) :
    (rounded roundEven negative n r d).magnitude % 2 = 0 := by
  change (n + (roundEven negative (guard r d) (sticky r d) (odd n)).toNat) % 2 = 0
  rw [roundEven_tie_decision negative n r d half]
  cases parity : odd n <;> simp [odd] at parity <;>
    simp only [Bool.toNat_false, Bool.toNat_true, Nat.add_zero] <;> omega

theorem roundEven_tie_value_even (negative : Bool) (n r d : Nat)
    (half : 2 * r = d) :
    (rounded roundEven negative n r d).value % 2 = 0 := by
  have even := roundEven_tie_magnitude_even negative n r d half
  unfold SignedInteger.value
  split <;> omega

-- Equality of the two neighboring distances is precisely the half test;
-- this is a statement about distances, independent of the policy circuit.
theorem neighboring_tie_iff (n r d : Nat) (hr : r < d) :
    (((n : Int) * d + r) - (n : Int) * d).natAbs =
      (((n : Int) * d + r) - ((n : Int) + 1) * d).natAbs ↔ 2 * r = d := by
  have lower := Int.natAbs_of_nonneg
    (a := ((n : Int) * d + r) - (n : Int) * d) (by omega)
  have upper := Int.ofNat_natAbs_of_nonpos
    (a := ((n : Int) * d + r) - ((n : Int) + 1) * d)
    (by rw [Int.add_mul]; omega)
  simp only [Int.add_mul, Int.one_mul] at upper ⊢
  omega

theorem roundEven_spec (negative : Bool) (n r d : Nat)
    (hd : 0 < d) (hr : r < d) :
    NearestSpec (numerator negative n r d) d
        (rounded roundEven negative n r d).value ∧
      (2 * r = d → (rounded roundEven negative n r d).value % 2 = 0) :=
  ⟨roundEven_nearest negative n r d hd hr,
    roundEven_tie_value_even negative n r d⟩

end Rounding

#print axioms Rounding.guard_iff
#print axioms Rounding.sticky_iff
#print axioms Rounding.roundDown_decision
#print axioms Rounding.roundUp_decision
#print axioms Rounding.roundEven_decision
#print axioms Rounding.rounded_sign
#print axioms Rounding.truncate_value
#print axioms Rounding.roundDown_spec
#print axioms Rounding.roundUp_spec
#print axioms Rounding.truncate_spec
#print axioms Rounding.roundEven_nearest
#print axioms Rounding.roundEven_tie_value_even
#print axioms Rounding.neighboring_tie_iff
#print axioms Rounding.roundEven_spec
