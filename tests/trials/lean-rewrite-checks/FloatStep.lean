import FloatOrder

/-!
Binary64 nextafter model for the non-NaN constructive dyad. `nextafter`
preserves the intended SK branch order and uses FloatOrder's signed ripple
comparator. Its raw increment is CheckedAddition.ripple; raw decrement is
complement . increment . complement. Raw arithmetic wraps modulo 2^64.

`reference` independently branches on numeric order, then changes the
sign-cleared binary64 magnitude. `NextAfterSpec` states immediate numeric
adjacency with no non-NaN binary64 encoding strictly between input and
result, and disallows stepping beyond the direction operand. Its order is
Extrema.less: sign/magnitude numeric ordering with the two zeros equal.
`nextafter_bit_exact` additionally proves equality with the reference and
fixes the output sign. The universal claim covers every pair of non-NaN
encodings, including both zeros, all subnormals, and both infinities.

These are pure bit-model proofs. They exclude NaN inputs/payload selection,
quieting, floating-point flags, errno, native/libm nextafter, native bitcasts,
SK translation and list traversal, shape/dtype validation, and the Mojo
compiler. Source-to-model correspondence is manually inspected separately.
Only Lean's bundled libraries are used; there are no unproved user axioms,
proof holes, or compiled-decision axioms.
-/

set_option maxRecDepth 4096

namespace FloatStep

open Extrema (sign magnitude)

abbrev Bits := BitVec 64
def mag (x : Bits) := (magnitude x).toNat
def rawInc (x : Bits) : Bits := CheckedAddition.ripple x 1
def rawDec (x : Bits) : Bits := ~~~rawInc (~~~x)

theorem rawInc_eq (x : Bits) : rawInc x = x + 1 := CheckedAddition.ripple_eq_add x 1

theorem rawDec_eq (x : Bits) : rawDec x = x - 1 := by
  apply BitVec.eq_of_toNat_eq
  simp only [rawDec, rawInc_eq, BitVec.toNat_not, BitVec.toNat_add, BitVec.toNat_sub]
  have h := x.isLt
  change 18446744073709551615 - ((18446744073709551615 - x.toNat + 1) % 18446744073709551616) =
    (18446744073709551615 + x.toNat) % 18446744073709551616
  omega

theorem raw_nat (x : Bits) : x.toNat = mag x + if sign x then 9223372036854775808 else 0 := by
  have hm := FloatPredicates.magnitude_nat x
  have hb := x.isLt
  have hs := BitVec.msb_eq_decide x
  change mag x = x.toNat % 9223372036854775808 at hm
  change sign x = decide (9223372036854775808 ≤ x.toNat) at hs
  cases h : sign x <;> simp [h] at hs ⊢ <;> omega

theorem mag_bound (x : Bits) : mag x < 9223372036854775808 := by
  have h := FloatPredicates.magnitude_nat x
  change mag x = x.toNat % 9223372036854775808 at h
  omega

theorem not_nan (x : Bits) : Extrema.nan x = false ↔ mag x ≤ 9218868437227405312 := by
  simp [Extrema.nan, mag, BitVec.lt_def]

theorem less_fields (x y : Bits) :
    Extrema.less x y =
      if mag x = 0 ∧ mag y = 0 then false
      else if sign x != sign y then sign x
      else if sign x then decide (mag y < mag x) else decide (mag x < mag y) := by
  simp [Extrema.less, mag, ← BitVec.toNat_inj, BitVec.lt_def]
  rfl

def pack (negative : Bool) (m : Nat) : Bits :=
  BitVec.ofNat 64 (m + if negative then 9223372036854775808 else 0)

theorem pack_nat (s : Bool) (m : Nat) (h : m < 9223372036854775808) :
    (pack s m).toNat = m + if s then 9223372036854775808 else 0 := by
  cases s <;> simp [pack, Nat.mod_eq_of_lt (show m < 18446744073709551616 by omega),
    Nat.mod_eq_of_lt (show m + 9223372036854775808 < 18446744073709551616 by omega)]

theorem pack_sign (s : Bool) (m : Nat) (h : m < 9223372036854775808) :
    sign (pack s m) = s := by
  simp only [sign, BitVec.msb_eq_decide, pack_nat s m h]
  cases s <;> simp <;> omega

theorem pack_mag (s : Bool) (m : Nat) (h : m < 9223372036854775808) :
    mag (pack s m) = m := by
  have hn := raw_nat (pack s m)
  rw [pack_sign s m h, pack_nat s m h] at hn
  omega

theorem pack_self (x : Bits) : pack (sign x) (mag x) = x := by
  apply BitVec.eq_of_toNat_eq
  rw [pack_nat _ _ (mag_bound x), raw_nat]

theorem inc_pack (s : Bool) (m : Nat) (h : m + 1 < 9223372036854775808) :
    rawInc (pack s m) = pack s (m+1) := by
  apply BitVec.eq_of_toNat_eq
  rw [rawInc_eq, BitVec.toNat_add, pack_nat _ _ (by omega), pack_nat _ _ h]
  change ((m + if s then 9223372036854775808 else 0) + 1) % 18446744073709551616 =
    m + 1 + if s then 9223372036854775808 else 0
  rw [Nat.mod_eq_of_lt (by cases s <;> simp_all <;> omega)]
  omega

theorem dec_pack (s : Bool) (m : Nat) (h : m < 9223372036854775808) (hz : 0 < m) :
    rawDec (pack s m) = pack s (m-1) := by
  apply BitVec.eq_of_toNat_eq
  rw [rawDec_eq, BitVec.toNat_sub, pack_nat _ _ h, pack_nat _ _ (by omega)]
  cases s <;> simp <;> omega

def isZero (x : Bits) : Bool := magnitude x == 0

theorem isZero_iff (x : Bits) : isZero x = true ↔ mag x = 0 := by
  simp [isZero, mag, ← BitVec.toNat_inj]

theorem isZero_eq (x : Bits) : isZero x = decide (mag x = 0) := by
  exact Bool.eq_iff_iff.mpr (by simp [isZero_iff])

def signedLeast (y : Bits) : Bits := (y &&& 0x8000000000000000) ||| 1

theorem signedLeast_eq (y : Bits) : signedLeast y = pack (sign y) 1 := by
  apply BitVec.eq_of_toNat_eq
  have h := FloatPredicates.sign_mask_nat y
  have hs : FloatPredicates.signBit y = sign y := by
    simp [FloatPredicates.signBit, sign, BitVec.slt_zero_eq_msb]
  change (y &&& 0x8000000000000000).toNat = 9223372036854775808 *
    (FloatPredicates.signBit y).toNat at h
  rw [hs] at h
  rw [signedLeast, BitVec.toNat_or, h, pack_nat _ _ (by decide)]
  cases sign y <;> decide

-- Boolean/ripple model of the intended SK implementation.
def nextafter (x y : Bits) : Bits :=
  if isZero x && isZero y then y
  else if isZero x then signedLeast y
  else if x == y then x
  else if FloatOrder.floatLessBit x y ^^ sign x then rawInc x else rawDec x

-- Numeric reference: nonzero positive magnitudes increase with value;
-- nonzero negative magnitudes decrease with value. This reference neither
-- increments/decrements a raw word nor consults the ripple comparator.
def reference (x y : Bits) : Bits :=
  if mag x = 0 ∧ mag y = 0 then y
  else if mag x = 0 then pack (sign y) 1
  else if x = y then x
  else if Extrema.less x y then
    if sign x then pack true (mag x - 1) else pack false (mag x + 1)
  else
    if sign x then pack true (mag x + 1) else pack false (mag x - 1)

theorem comparator_numeric (x y : Bits) (h : ¬ (mag x = 0 ∧ mag y = 0)) :
    FloatOrder.floatLessBit x y = Extrema.less x y := by
  rw [FloatOrder.floatLessBit_magnitude, less_fields]
  rw [ite_eq_right h]
  rfl

theorem nextafter_eq_reference (x y : Bits) (hx : Extrema.nan x = false) :
    nextafter x y = reference x y := by
  have bound := (not_nan x).mp hx
  by_cases zeroX : mag x = 0
  · by_cases zeroY : mag y = 0 <;>
      simp [nextafter, reference, isZero_eq, zeroX, zeroY, signedLeast_eq]
  · have hz : isZero x = false := by cases h : isZero x <;> simp_all [isZero_iff]
    simp only [nextafter, hz, Bool.false_and, Bool.false_eq_true, ↓reduceIte,
      reference, zeroX, false_and]
    by_cases equal : x = y
    · simp [equal]
    · simp only [beq_eq_false_iff_ne.mpr equal, Bool.false_eq_true, ↓reduceIte,
        ite_eq_right equal, comparator_numeric x y (by simp [zeroX])]
      have self := pack_self x
      have inc := inc_pack (sign x) (mag x) (by omega)
      have dec := dec_pack (sign x) (mag x) (mag_bound x) (by omega)
      rw [self] at inc dec
      cases hs : sign x <;> cases hl : Extrema.less x y <;>
        simp_all only [Bool.xor_false, Bool.xor_true, Bool.not_false,
          Bool.not_true, Bool.false_eq_true, ↓reduceIte]

-- Equality and strict order here identify the two signed-zero encodings.
abbrev NumericEq (x y : Bits) : Prop :=
  Extrema.less x y = false ∧ Extrema.less y x = false

theorem numeric_eq_iff (x y : Bits) :
    NumericEq x y ↔ (mag x = 0 ∧ mag y = 0) ∨ x = y := by
  have same := FloatOrder.same_bits x y
  have equalMag : x = y → mag x = mag y := by intro h; simp [h]
  have equalSign : x = y → sign x = sign y := by intro h; simp [h]
  change (sign x = sign y → mag x = mag y → x = y) at same
  cases sx : sign x <;> cases sy : sign y <;>
    simp [NumericEq, less_fields, sx, sy] at same equalMag equalSign ⊢ <;> grind

def ImmediateAbove (x r : Bits) : Prop :=
  Extrema.less x r = true ∧
    ∀ z : Bits, Extrema.nan z = false →
      ¬ (Extrema.less x z = true ∧ Extrema.less z r = true)

-- A one-unit change of same-sign binary64 magnitude is an immediate
-- numeric step, including the last subnormal/zero and finite/infinite gaps.
theorem adjacent_magnitudes (x r : Bits) (hs : sign x = sign r)
    (hm : if sign x then mag x = mag r + 1 else mag r = mag x + 1) :
    ImmediateAbove x r := by
  constructor
  · cases sx : sign x <;> cases sr : sign r <;>
      simp_all [less_fields] <;> omega
  · intro z _ between
    cases sx : sign x <;> cases sr : sign r <;> cases sz : sign z <;>
      simp_all [less_fields] <;> omega

-- Around zero the result carries the direction operand's sign.
theorem zero_to_positive (x r : Bits) (hx : mag x = 0)
    (hr : mag r = 1) (sr : sign r = false) : ImmediateAbove x r := by
  constructor
  · cases sx : sign x <;> simp [less_fields, hx, hr, sx, sr]
  · intro z _ between
    cases sx : sign x <;> cases sz : sign z <;>
      simp_all [less_fields] <;> omega

theorem negative_to_zero (r x : Bits) (hx : mag x = 0)
    (hr : mag r = 1) (sr : sign r = true) : ImmediateAbove r x := by
  constructor
  · cases sx : sign x <;> simp [less_fields, hx, hr, sx, sr]
  · intro z _ between
    cases sx : sign x <;> cases sz : sign z <;>
      simp_all [less_fields] <;> omega

-- Numeric nextafter semantics, independently stated without raw-word
-- arithmetic: equality returns y; otherwise move toward y with no
-- representable non-NaN number strictly between x and the result.
def NextAfterSpec (x y r : Bits) : Prop :=
  Extrema.nan r = false ∧
    if NumericEq x y then r = y
    else if Extrema.less x y then
      ImmediateAbove x r ∧ Extrema.less y r = false
    else ImmediateAbove r x ∧ Extrema.less r y = false

theorem upward_spec (x y r : Bits) (hx : Extrema.nan x = false)
    (hy : Extrema.nan y = false) (hxy : Extrema.less x y = true)
    (hs : sign x = sign r)
    (hm : if sign x then mag x = mag r + 1 else mag r = mag x + 1) :
    Extrema.nan r = false ∧ ImmediateAbove x r ∧ Extrema.less y r = false := by
  have bx := (not_nan x).mp hx
  have by' := (not_nan y).mp hy
  have adj := adjacent_magnitudes x r hs hm
  refine ⟨?_, adj, ?_⟩
  · rw [not_nan]
    cases sx : sign x <;> cases sy : sign y <;> cases sr : sign r <;>
      simp_all [less_fields] <;> omega
  · cases sx : sign x <;> cases sy : sign y <;> cases sr : sign r <;>
      simp_all [less_fields] <;> omega

theorem downward_spec (x y r : Bits) (hx : Extrema.nan x = false)
    (hy : Extrema.nan y = false) (hyx : Extrema.less y x = true)
    (hs : sign x = sign r)
    (hm : if sign x then mag r = mag x + 1 else mag x = mag r + 1) :
    Extrema.nan r = false ∧ ImmediateAbove r x ∧ Extrema.less r y = false := by
  have bx := (not_nan x).mp hx
  have by' := (not_nan y).mp hy
  have adj := adjacent_magnitudes r x hs.symm (by simpa only [← hs] using hm)
  refine ⟨?_, adj, ?_⟩
  · rw [not_nan]
    cases sx : sign x <;> cases sy : sign y <;> cases sr : sign r <;>
      simp_all [less_fields] <;> omega
  · cases sx : sign x <;> cases sy : sign y <;> cases sr : sign r <;>
      simp_all [less_fields] <;> omega

theorem reverse_less (x y : Bits) (hne : ¬ NumericEq x y)
    (hxy : Extrema.less x y = false) : Extrema.less y x = true := by
  cases h : Extrema.less y x <;> simp_all [NumericEq]

theorem zero_step_spec (x y : Bits) (hx : mag x = 0) (hy : mag y ≠ 0) :
    NextAfterSpec x y (pack (sign y) 1) := by
  have hr := pack_mag (sign y) 1 (by decide)
  have sr := pack_sign (sign y) 1 (by decide)
  have different : x ≠ y := by intro h; rw [h] at hx; exact hy hx
  have neq : ¬ NumericEq x y := by simp [numeric_eq_iff, hx, hy, different]
  have hn : Extrema.nan (pack (sign y) 1) = false := by rw [not_nan, hr]; decide
  refine ⟨hn, ?_⟩
  simp only [ite_eq_right neq]
  cases sy : sign y
  · rw [sy] at hr sr
    have up : ImmediateAbove x (pack false 1) :=
      zero_to_positive x _ hx hr sr
    have order : Extrema.less x y = true := by
      cases sx : sign x <;> simp [less_fields, hx, hy, sx, sy] <;> omega
    rw [order]
    refine ⟨up, ?_⟩
    cases sx : sign x <;> simp [less_fields, sr, hr, sy] <;> omega
  · rw [sy] at hr sr
    have down : ImmediateAbove (pack true 1) x :=
      negative_to_zero _ x hx hr sr
    have order : Extrema.less x y = false := by
      cases sx : sign x <;> simp [less_fields, hx, hy, sx, sy] <;> omega
    rw [order]
    refine ⟨down, ?_⟩
    simp [less_fields, sr, hr, sy]
    omega

theorem reference_spec (x y : Bits) (hx : Extrema.nan x = false)
    (hy : Extrema.nan y = false) : NextAfterSpec x y (reference x y) := by
  have bx := (not_nan x).mp hx
  by_cases zx : mag x = 0
  · by_cases zy : mag y = 0
    · have eq : NumericEq x y := (numeric_eq_iff x y).mpr (Or.inl ⟨zx, zy⟩)
      simpa [reference, zx, zy, NextAfterSpec, eq] using hy
    · simpa only [reference, zx, zy, true_and, ite_false, ite_true] using
        zero_step_spec x y zx zy
  · by_cases equal : x = y
    · subst y
      have eq : NumericEq x x := (numeric_eq_iff x x).mpr (Or.inr rfl)
      simpa [reference, NextAfterSpec, zx, eq] using hx
    · have neq : ¬ NumericEq x y := by simp [numeric_eq_iff, zx, equal]
      have plusBound : mag x + 1 < 9223372036854775808 := by omega
      have minusBound : mag x - 1 < 9223372036854775808 := by omega
      have nonzero : 0 < mag x := by omega
      simp only [reference, zx, false_and, ↓reduceIte, ite_eq_right equal]
      cases order : Extrema.less x y
      · have rev := reverse_less x y neq order
        cases sx : sign x
        · have hm := pack_mag false (mag x - 1) minusBound
          have hs := pack_sign false (mag x - 1) minusBound
          have result := downward_spec x y (pack false (mag x - 1)) hx hy rev
            (by simpa only [sx] using hs.symm)
            (by simp only [sx, Bool.false_eq_true, ↓reduceIte, hm]; omega)
          simpa only [sx, Bool.false_eq_true, ↓reduceIte, NextAfterSpec,
            ite_eq_right neq, order] using result
        · have hm := pack_mag true (mag x + 1) plusBound
          have hs := pack_sign true (mag x + 1) plusBound
          have result := downward_spec x y (pack true (mag x + 1)) hx hy rev
            (by simpa only [sx] using hs.symm)
            (by simp only [sx, ↓reduceIte, hm])
          simpa only [sx, ↓reduceIte, NextAfterSpec, ite_eq_right neq, order,
            Bool.false_eq_true] using result
      · cases sx : sign x
        · have hm := pack_mag false (mag x + 1) plusBound
          have hs := pack_sign false (mag x + 1) plusBound
          have result := upward_spec x y (pack false (mag x + 1)) hx hy order
            (by simpa only [sx] using hs.symm)
            (by simp only [sx, Bool.false_eq_true, ↓reduceIte, hm])
          simpa only [sx, Bool.false_eq_true, ↓reduceIte, NextAfterSpec,
            ite_eq_right neq, order] using result
        · have hm := pack_mag true (mag x - 1) minusBound
          have hs := pack_sign true (mag x - 1) minusBound
          have result := upward_spec x y (pack true (mag x - 1)) hx hy order
            (by simpa only [sx] using hs.symm)
            (by simp only [sx, ↓reduceIte, hm]; omega)
          simpa only [sx, ↓reduceIte, NextAfterSpec, ite_eq_right neq, order] using result

theorem nextafter_correct (x y : Bits) (hx : Extrema.nan x = false)
    (hy : Extrema.nan y = false) : NextAfterSpec x y (nextafter x y) := by
  rw [nextafter_eq_reference x y hx]
  exact reference_spec x y hx hy

theorem nextafter_sign (x y : Bits) (hx : Extrema.nan x = false) :
    sign (nextafter x y) = if mag x = 0 then sign y else sign x := by
  rw [nextafter_eq_reference x y hx]
  have bound := (not_nan x).mp hx
  by_cases zx : mag x = 0
  · by_cases zy : mag y = 0 <;>
      simp [reference, zx, zy, pack_sign _ 1 (by decide)]
  · by_cases equal : x = y
    · subst y
      simp [reference, zx]
    · have hp : mag x + 1 < 9223372036854775808 := by omega
      have hm : mag x - 1 < 9223372036854775808 := by omega
      cases order : Extrema.less x y <;> cases sx : sign x <;>
        simp [reference, zx, equal, order, sx, pack_sign _ _ hp, pack_sign _ _ hm]

theorem signed_zero_tie (sx sy : Bool) :
    nextafter (pack sx 0) (pack sy 0) = pack sy 0 := by
  simp [nextafter, isZero_eq, pack_mag _ 0 (by decide)]

theorem zero_to_nonzero (x y : Bits) (hx : mag x = 0) (hy : mag y ≠ 0) :
    nextafter x y = pack (sign y) 1 := by
  simp [nextafter, isZero_eq, hx, hy, signedLeast_eq]

-- These fixed endpoints expose the generic theorem's signed-zero,
-- subnormal and infinity conventions; `decide` is kernel checked.
theorem boundary_examples :
    nextafter 0x0000000000000001 0x8000000000000000 = 0x0000000000000000 ∧
    nextafter 0x8000000000000001 0x0000000000000000 = 0x8000000000000000 ∧
    nextafter 0x000fffffffffffff 0x7ff0000000000000 = 0x0010000000000000 ∧
    nextafter 0x0010000000000000 0 = 0x000fffffffffffff ∧
    nextafter 0x7fefffffffffffff 0x7ff0000000000000 = 0x7ff0000000000000 ∧
    nextafter 0x7ff0000000000000 0 = 0x7fefffffffffffff ∧
    nextafter 0xffefffffffffffff 0xfff0000000000000 = 0xfff0000000000000 ∧
    nextafter 0xfff0000000000000 0 = 0xffefffffffffffff := by
  simp (disch := decide) only [nextafter_eq_reference]
  decide

-- Adds the encoding convention to the numeric-neighbor specification.
theorem nextafter_bit_exact (x y : Bits) (hx : Extrema.nan x = false)
    (hy : Extrema.nan y = false) :
    nextafter x y = reference x y ∧
    NextAfterSpec x y (nextafter x y) ∧
    sign (nextafter x y) = if mag x = 0 then sign y else sign x := by
  exact ⟨nextafter_eq_reference x y hx, nextafter_correct x y hx hy,
    nextafter_sign x y hx⟩

end FloatStep

#print axioms FloatStep.rawInc_eq
#print axioms FloatStep.rawDec_eq
#print axioms FloatStep.nextafter_eq_reference
#print axioms FloatStep.numeric_eq_iff
#print axioms FloatStep.adjacent_magnitudes
#print axioms FloatStep.reference_spec
#print axioms FloatStep.nextafter_correct
#print axioms FloatStep.nextafter_sign
#print axioms FloatStep.signed_zero_tie
#print axioms FloatStep.zero_to_nonzero
#print axioms FloatStep.boundary_examples
#print axioms FloatStep.nextafter_bit_exact
