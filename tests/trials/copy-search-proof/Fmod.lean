import Std

/-!
Natural-number model of the finite binary64 fmod shift/subtract recurrence.
`reduce` subtracts at most once. `loop` reduces before testing the remaining
exponent gap, and stops early at zero, as in `reduceNext` in `arrays.sk`.

The theorems allow every significand in the stated intervals. `bitPrefix`
establishes the invariant for an unnormalized (subnormal) divisor. The
`finiteFmod_eq_mod` theorem includes both initial magnitude-comparison branches.
Exponents use a common integer unit, so
the fixed binary64 factor 2^(-1075) is absent. The mathematical inputs, shifts,
comparison and subtraction are exact Nat operations. This is not a proof of
SK evaluation, bit-list decoding, 55-bit wrapSubtract, Float64 packing,
signed zero, sign restoration, validation, or the native fmod implementation.
-/
namespace Fmod

/-- A single trial subtraction, retaining the input on underflow. -/
def reduce (x y : Nat) : Nat := if y ≤ x then x - y else x

/-- The pre-shift remainder is strictly below the nonzero divisor. -/
theorem reduce_lt {x y : Nat} (_positive : 0 < y) (bound : x < 2 * y) :
    reduce x y < y := by
  unfold reduce
  split <;> omega

theorem reduce_mod (x y : Nat) : reduce x y % y = x % y := by
  unfold reduce
  split
  · exact (Nat.mod_eq_sub_mod ‹y ≤ x›).symm
  · rfl

theorem reduce_eq_mod {x y : Nat} (positive : 0 < y) (bound : x < 2 * y) :
    reduce x y = x % y := by
  rw [← reduce_mod x y, Nat.mod_eq_of_lt (reduce_lt positive bound)]

/-- After each reduction, a left shift restores the same input bound. -/
theorem step_invariant {x y : Nat} (positive : 0 < y) (bound : x < 2 * y) :
    reduce x y < y ∧ 2 * reduce x y < 2 * y := by
  have h := reduce_lt positive bound
  omega

private theorem reduce_scaled_mod (x y factor : Nat) :
    (reduce x y * factor) % y = (x * factor) % y := by
  rw [Nat.mul_mod (reduce x y) factor y, reduce_mod, ← Nat.mul_mod x factor y]

private theorem scaled_mod_congr {a b y : Nat} (same : a % y = b % y) (factor : Nat) :
    (a * factor) % y = (b * factor) % y := by
  rw [Nat.mul_mod a factor y, Nat.mul_mod b factor y, same]

/-- `gap` is the number of shifts still allowed, not a truncating fuel. -/
def loop (y x : Nat) : Nat → Nat
  | 0 => reduce x y
  | gap + 1 =>
      let remainder := reduce x y
      if remainder = 0 then 0 else loop y (2 * remainder) gap

theorem loop_eq_mod {y x : Nat} (positive : 0 < y) (bound : x < 2 * y)
    (gap : Nat) : loop y x gap = (x * 2 ^ gap) % y := by
  induction gap generalizing x with
  | zero => simpa only [loop, Nat.pow_zero, Nat.mul_one] using reduce_eq_mod positive bound
  | succ gap ih =>
      simp only [loop]
      by_cases zero : reduce x y = 0
      · rw [ite_eq_left zero]
        symm
        calc
          (x * 2 ^ (gap + 1)) % y = (reduce x y * 2 ^ (gap + 1)) % y :=
            (reduce_scaled_mod x y _).symm
          _ = 0 := by simp only [zero, Nat.zero_mul, Nat.zero_mod]
      · rw [ite_eq_right zero, ih (step_invariant positive bound).2]
        calc
          (2 * reduce x y * 2 ^ gap) % y = (reduce x y * 2 ^ (gap + 1)) % y := by
            simp only [Nat.pow_succ, Nat.mul_comm, Nat.mul_assoc]
          _ = (x * 2 ^ (gap + 1)) % y := reduce_scaled_mod x y _

theorem loop_lt {y x : Nat} (positive : 0 < y) (bound : x < 2 * y) (gap : Nat) :
    loop y x gap < y := by
  rw [loop_eq_mod positive bound]
  exact Nat.mod_lt _ positive

/-- Counts actual trial subtractions, including the initial comparison. -/
def reductions (y x : Nat) : Nat → Nat
  | 0 => 1
  | gap + 1 =>
      if reduce x y = 0 then 1 else 1 + reductions y (2 * reduce x y) gap

theorem reductions_bound (y x gap : Nat) :
    1 ≤ reductions y x gap ∧ reductions y x gap ≤ gap + 1 := by
  induction gap generalizing x with
  | zero => simp only [reductions]; omega
  | succ gap ih =>
      simp only [reductions]
      split
      · omega
      · have h := ih (2 * reduce x y)
        omega

/-- `p = 52` for a normal binary64 significand, including its hidden bit. -/
def Normalized (p significand : Nat) : Prop :=
  2 ^ p ≤ significand ∧ significand < 2 ^ (p + 1)

theorem normalized_positive {p y : Nat} (normal : Normalized p y) : 0 < y := by
  have h : 0 < 2 ^ p := Nat.two_pow_pos p
  exact Nat.lt_of_lt_of_le h normal.1

theorem normalized_start {p x y : Nat} (dividend : x < 2 ^ (p + 1))
    (divisor : Normalized p y) : x < 2 * y := by
  have h := divisor.1
  rw [Nat.pow_succ] at dividend
  omega

/-- Smaller exponents always compare smaller, even at adjacent boundaries. -/
theorem smaller_exponent {p x y ex ey : Nat} (dividend : x < 2 ^ (p + 1))
    (divisor : Normalized p y) (exponent : ex < ey) :
    x * 2 ^ ex < y * 2 ^ ey := by
  have start := normalized_start dividend divisor
  have powers : 2 ^ (ex + 1) ≤ 2 ^ ey :=
    Nat.pow_le_pow_right (by decide) (by omega)
  calc
    x * 2 ^ ex < (2 * y) * 2 ^ ex :=
      Nat.mul_lt_mul_of_pos_right start (Nat.two_pow_pos ex)
    _ = y * 2 ^ (ex + 1) := by
      simp only [Nat.pow_succ, Nat.mul_comm, Nat.mul_assoc]
    _ ≤ y * 2 ^ ey := Nat.mul_le_mul_left y powers

/-- The initial magnitude comparison justifies natural exponent subtraction. -/
theorem comparison_gap {p x y ex ey : Nat} (dividend : x < 2 ^ (p + 1))
    (divisor : Normalized p y) (comparison : y * 2 ^ ey ≤ x * 2 ^ ex) : ey ≤ ex := by
  by_cases h : ey ≤ ex
  · exact h
  · have smaller := smaller_exponent dividend divisor (by omega : ex < ey)
    omega

/-- Nonnegative magnitudes, expressed in the same integer unit. -/
def normalizedFmod (x y ex ey : Nat) : Nat :=
  if x * 2 ^ ex < y * 2 ^ ey then x * 2 ^ ex
  else loop y x (ex - ey) * 2 ^ ey

/-- Normalized divisor, arbitrary admissible dividend, and both comparison
branches. No approximation or floating arithmetic occurs in this model. -/
theorem normalizedFmod_eq_mod {p x y ex ey : Nat} (dividend : x < 2 ^ (p + 1))
    (divisor : Normalized p y) :
    normalizedFmod x y ex ey = (x * 2 ^ ex) % (y * 2 ^ ey) := by
  unfold normalizedFmod
  split
  next smaller => exact (Nat.mod_eq_of_lt smaller).symm
  next larger =>
    have gap := comparison_gap (ex := ex) (ey := ey) dividend divisor (by omega)
    have scale : x * 2 ^ ex = (x * 2 ^ (ex - ey)) * 2 ^ ey := by
      rw [Nat.mul_assoc, ← Nat.pow_add, Nat.sub_add_cancel gap]
    rw [loop_eq_mod (normalized_positive divisor) (normalized_start dividend divisor),
      scale, Nat.mul_mod_mul_right]

/-- All recursive inputs and post-reduction remainders fit below the stated
working-width bound, independently of the remaining exponent gap. -/
def SafeRun (y x : Nat) : Nat → Prop
  | 0 => x < 2 * y ∧ reduce x y < y
  | gap + 1 => x < 2 * y ∧ reduce x y < y ∧
      (reduce x y ≠ 0 → SafeRun y (2 * reduce x y) gap)

theorem safeRun {y x : Nat} (positive : 0 < y) (bound : x < 2 * y) (gap : Nat) :
    SafeRun y x gap := by
  induction gap generalizing x with
  | zero => exact ⟨bound, reduce_lt positive bound⟩
  | succ gap ih =>
      exact ⟨bound, reduce_lt positive bound, fun _ => ih (step_invariant positive bound).2⟩

/-- Applies to every loop input admitted by `SafeRun`, and to every bit-inserted
input admitted by `SafePrefix` below. For binary64, `p + 2 = 54`. -/
theorem working_width {p y x : Nat} (positive : 0 < y) (divisor : y < 2 ^ (p + 1))
    (bound : x < 2 * y) : x < 2 ^ (p + 2) ∧ reduce x y < 2 ^ (p + 1) := by
  constructor
  · calc
      x < 2 * y := bound
      _ < 2 * 2 ^ (p + 1) := Nat.mul_lt_mul_of_pos_left divisor (by decide)
      _ = 2 ^ (p + 2) := by simp only [Nat.pow_succ, Nat.mul_comm]
  · exact Nat.lt_trans (reduce_lt positive bound) divisor

/-- The exact subtraction fits the signed 55-bit interval. Connecting this
fact to the SK ripple-carry circuit remains outside the model. -/
theorem difference_fits_signed55 {x y : Nat} (left : x < 2 ^ 54) (right : y < 2 ^ 54) :
    -(2 ^ 54 : Int) < (x : Int) - (y : Int) ∧
      (x : Int) - (y : Int) < (2 ^ 54 : Int) := by
  omega

/-- Binary64 normal divisor: at most 2046 reductions (2045 shifts), input
below 2^54, and reduced remainder below 2^53. -/
theorem binary64_normal_bounds {x y ex ey : Nat} (dividend : x < 2 ^ 53)
    (divisor : Normalized 52 y) (finiteX : ex ≤ 2046) (finiteY : 1 ≤ ey) :
    SafeRun y x (ex - ey) ∧ x < 2 ^ 54 ∧ loop y x (ex - ey) < 2 ^ 53 ∧
      reductions y x (ex - ey) ≤ 2046 := by
  have positive := normalized_positive divisor
  have start := normalized_start dividend divisor
  have result := loop_lt positive start (ex - ey)
  have count := (reductions_bound y x (ex - ey)).2
  have upper := divisor.2
  exact ⟨safeRun positive start _, by omega, by omega, by omega⟩

/-- Read bits most significant first, matching `reverse (take 53 mantissa)`. -/
def readBits (accumulator : Nat) : List Bool → Nat
  | [] => accumulator
  | bit :: rest => readBits (2 * accumulator + bit.toNat) rest

/-- The subnormal-divisor prefix is ordinary bitwise long division. -/
def bitPrefix (y accumulator : Nat) : List Bool → Nat
  | [] => accumulator
  | bit :: rest => bitPrefix y (reduce (2 * accumulator + bit.toNat) y) rest

private theorem readBits_mod_congr {a b y : Nat} (same : a % y = b % y)
    (bits : List Bool) : readBits a bits % y = readBits b bits % y := by
  induction bits generalizing a b with
  | nil => exact same
  | cons bit rest ih =>
      apply ih
      rw [Nat.add_mod (2 * a) bit.toNat y, Nat.add_mod (2 * b) bit.toNat y,
        Nat.mul_mod 2 a y, Nat.mul_mod 2 b y, same]

theorem prefix_eq_mod {y accumulator : Nat} (positive : 0 < y)
    (bound : accumulator < y) (bits : List Bool) :
    bitPrefix y accumulator bits = readBits accumulator bits % y := by
  induction bits generalizing accumulator with
  | nil => exact (Nat.mod_eq_of_lt bound).symm
  | cons bit rest ih =>
      have next : 2 * accumulator + bit.toNat < 2 * y := by
        have h := bit.toNat_lt
        omega
      change bitPrefix y (reduce (2 * accumulator + bit.toNat) y) rest =
        readBits (2 * accumulator + bit.toNat) rest % y
      rw [ih (reduce_lt positive next)]
      exact readBits_mod_congr (reduce_mod _ _) rest

theorem prefix_lt {y : Nat} (positive : 0 < y) (bits : List Bool) :
    bitPrefix y 0 bits < y := by
  rw [prefix_eq_mod positive positive]
  exact Nat.mod_lt _ positive

/-- Every prefix trial subtraction satisfies the same one-subtraction bound. -/
def SafePrefix (y accumulator : Nat) : List Bool → Prop
  | [] => accumulator < y
  | bit :: rest => accumulator < y ∧ 2 * accumulator + bit.toNat < 2 * y ∧
      SafePrefix y (reduce (2 * accumulator + bit.toNat) y) rest

theorem safePrefix {y accumulator : Nat} (positive : 0 < y)
    (bound : accumulator < y) (bits : List Bool) : SafePrefix y accumulator bits := by
  induction bits generalizing accumulator with
  | nil => exact bound
  | cons bit rest ih =>
      have next : 2 * accumulator + bit.toNat < 2 * y := by
        have h := bit.toNat_lt
        omega
      exact ⟨bound, next, ih (reduce_lt positive next)⟩

private theorem readBits_bound (accumulator : Nat) (bits : List Bool) :
    readBits accumulator bits < (accumulator + 1) * 2 ^ bits.length := by
  induction bits generalizing accumulator with
  | nil => simp only [readBits, List.length_nil, Nat.pow_zero, Nat.mul_one]; omega
  | cons bit rest ih =>
      have bitBound := bit.toNat_le
      calc
        readBits accumulator (bit :: rest) <
            (2 * accumulator + bit.toNat + 1) * 2 ^ rest.length := ih _
        _ ≤ ((accumulator + 1) * 2) * 2 ^ rest.length :=
          Nat.mul_le_mul_right _ (by omega)
        _ = (accumulator + 1) * 2 ^ (bit :: rest).length := by
          simp only [List.length_cons, Nat.pow_succ, Nat.mul_comm, Nat.mul_assoc]

/-- The 53-bit prefix and following exponent loop compute the scaled modulus
for every nonzero divisor, including all subnormal significands. -/
theorem prefix_loop_eq_mod {y : Nat} (positive : 0 < y) (bits : List Bool) (gap : Nat) :
    loop y (bitPrefix y 0 bits) gap = (readBits 0 bits * 2 ^ gap) % y := by
  have start := prefix_lt positive bits
  rw [loop_eq_mod positive (by omega : bitPrefix y 0 bits < 2 * y)]
  apply scaled_mod_congr
  rw [prefix_eq_mod positive positive, Nat.mod_mod]

/-- Selects the two starts used by the experimental finite algorithm. -/
def start (p y : Nat) (bits : List Bool) : Nat :=
  if y < 2 ^ p then bitPrefix y 0 bits else readBits 0 bits

/-- Complete finite-magnitude recurrence, before output normalization/packing. -/
def finiteFmod (p : Nat) (bits : List Bool) (y ex ey : Nat) : Nat :=
  let x := readBits 0 bits
  if x * 2 ^ ex < y * 2 ^ ey then x * 2 ^ ex
  else loop y (start p y bits) (ex - ey) * 2 ^ ey

/-- `effectiveY` states the subnormal encoding rule. At the normal boundary
`y = 2^p`, the single-subtraction path is selected. -/
theorem finiteFmod_eq_mod {p y ex ey : Nat} (bits : List Bool)
    (length : bits.length = p + 1) (positive : 0 < y) (divisor : y < 2 ^ (p + 1))
    (effectiveX : 1 ≤ ex) (effectiveY : y < 2 ^ p → ey = 1) :
    finiteFmod p bits y ex ey = (readBits 0 bits * 2 ^ ex) % (y * 2 ^ ey) := by
  have dividend : readBits 0 bits < 2 ^ (p + 1) := by
    simpa only [length, Nat.zero_add, Nat.one_mul] using readBits_bound 0 bits
  simp only [finiteFmod]
  split
  next smaller => exact (Nat.mod_eq_of_lt smaller).symm
  next larger =>
    have gap : ey ≤ ex := by
      by_cases subnormal : y < 2 ^ p
      · rw [effectiveY subnormal]
        exact effectiveX
      · exact comparison_gap dividend ⟨by omega, divisor⟩ (by omega)
    have scale : readBits 0 bits * 2 ^ ex =
        (readBits 0 bits * 2 ^ (ex - ey)) * 2 ^ ey := by
      rw [Nat.mul_assoc, ← Nat.pow_add, Nat.sub_add_cancel gap]
    have recurrence : loop y (start p y bits) (ex - ey) =
        (readBits 0 bits * 2 ^ (ex - ey)) % y := by
      unfold start
      split
      · exact prefix_loop_eq_mod positive bits _
      · exact loop_eq_mod positive (normalized_start dividend ⟨by omega, divisor⟩) _
    rw [recurrence, scale, Nat.mul_mod_mul_right]

/-- A prefix performs one reduction per bit, with no early exit. -/
def prefixReductions : List Bool → Nat
  | [] => 0
  | _ :: rest => 1 + prefixReductions rest

theorem prefixReductions_eq_length (bits : List Bool) : prefixReductions bits = bits.length := by
  induction bits with
  | nil => rfl
  | cons bit rest ih => simp only [prefixReductions, List.length_cons, ih, Nat.add_comm]

/-- Counts only trial subtractions in `finiteFmod`, excluding output packing. -/
def finiteReductions (p : Nat) (bits : List Bool) (y ex ey : Nat) : Nat :=
  if readBits 0 bits * 2 ^ ex < y * 2 ^ ey then 0
  else (if y < 2 ^ p then prefixReductions bits else 0) +
    reductions y (start p y bits) (ex - ey)

/-- At most 2045 exponent shifts, plus the initial loop reduction; subnormal
divisors add exactly 53 prefix reductions on the non-early-return path. -/
theorem binary64_finite_reductions {bits : List Bool} {y ex ey : Nat}
    (length : bits.length = 53) (finiteX : ex ≤ 2046) (effectiveY : 1 ≤ ey) :
    finiteReductions 52 bits y ex ey ≤ (if y < 2 ^ 52 then 2099 else 2046) := by
  simp only [finiteReductions]
  split
  · split <;> omega
  · have count := (reductions_bound y (start 52 y bits) (ex - ey)).2
    simp only [prefixReductions_eq_length, length]
    by_cases subnormal : y < 2 ^ 52
    · simp only [ite_eq_left subnormal]
      omega
    · simp only [ite_eq_right subnormal]
      omega

example : normalizedFmod 13 11 3 1 = (13 * 2 ^ 3) % (11 * 2 ^ 1) := by decide
example : normalizedFmod 8 15 0 1 = 8 := by decide
example : loop 11 13 3 = 5 := by decide
example : reductions 11 11 2045 = 1 := by decide
example : bitPrefix 3 0 [true, false, true, true] = 2 := by decide
example : finiteFmod 3 [true, false, true, true] 3 3 1 = 4 := by decide

end Fmod

#print axioms Fmod.reduce_eq_mod
#print axioms Fmod.step_invariant
#print axioms Fmod.loop_eq_mod
#print axioms Fmod.reductions_bound
#print axioms Fmod.comparison_gap
#print axioms Fmod.normalizedFmod_eq_mod
#print axioms Fmod.safeRun
#print axioms Fmod.working_width
#print axioms Fmod.difference_fits_signed55
#print axioms Fmod.binary64_normal_bounds
#print axioms Fmod.prefix_eq_mod
#print axioms Fmod.safePrefix
#print axioms Fmod.prefix_loop_eq_mod
#print axioms Fmod.finiteFmod_eq_mod
#print axioms Fmod.prefixReductions_eq_length
#print axioms Fmod.binary64_finite_reductions
