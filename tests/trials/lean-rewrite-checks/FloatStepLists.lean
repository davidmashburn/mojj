import FloatStep

/-!
Low-first list correspondence for `constructive/arrays.sk`'s raw stepping.
`inc` follows `carry`/`incBody`: complement the head, recur only for a set
head, and drop carry at the end. `dec` is map-not / inc / map-not.
The arithmetic lemmas hold for every finite Boolean list; the decoder
correspondence uses precisely 64 digits and connects to FloatStep's
CheckedAddition-backed raw increment and complement-based decrement.

The binary64 list branch models reuse FloatPredicates' concrete field-list
operations and FloatOrder's existing ripple-backed comparator boundary.
They do not verify Scott-list encodings, SK evaluation/translation, the
fixed-point combinator, noun traversal, dtype/shape gates, native bitcasts,
floating-point flags, or the Mojo compiler. Source-to-model correspondence
is manually inspected. Only Lean's bundled libraries are used.
-/

namespace FloatStepLists

open FloatPredicates.Constructive (decode value zeros)

def inc : List Bool → List Bool
  | [] => []
  | bit :: bits => (!bit) :: (if bit then inc bits else bits)

def dec (bits : List Bool) : List Bool := (inc (bits.map Bool.not)).map Bool.not

theorem inc_length (bits : List Bool) : (inc bits).length = bits.length := by
  induction bits with
  | nil => rfl
  | cons bit bits ih => cases bit <;> simp [inc, ih]

theorem dec_length (bits : List Bool) : (dec bits).length = bits.length := by
  simp [dec, inc_length]

-- The discarded carry is one exactly when every original digit was set.
theorem inc_value_carry (bits : List Bool) :
    value (inc bits) + 2^bits.length * (bits.foldr Bool.and true).toNat =
      value bits + 1 := by
  induction bits with
  | nil => rfl
  | cons bit bits ih =>
    cases bit <;> cases carry : bits.foldr Bool.and true <;>
      simp [inc, value, Nat.pow_succ, carry] at ih ⊢ <;> omega

theorem inc_mod (bits : List Bool) :
    value (inc bits) = (value bits + 1) % 2^bits.length := by
  have carry := inc_value_carry bits
  have bound := FloatPredicates.Constructive.value_lt (inc bits)
  rw [inc_length] at bound
  cases h : bits.foldr Bool.and true
  · simp only [h, Bool.toNat_false, Nat.mul_zero, Nat.add_zero] at carry
    rw [← carry, Nat.mod_eq_of_lt bound]
  · simp only [h, Bool.toNat_true, Nat.mul_one] at carry
    rw [← carry, Nat.add_mod_right, Nat.mod_eq_of_lt bound]

theorem complement_value (bits : List Bool) :
    value (bits.map Bool.not) + value bits + 1 = 2^bits.length := by
  induction bits with
  | nil => rfl
  | cons bit bits ih => cases bit <;> simp [value, Nat.pow_succ] <;> omega

theorem complement_correct (bits : List Bool) (length_eq : bits.length = 64) :
    decode (bits.map Bool.not) = ~~~decode bits := by
  apply BitVec.eq_of_toNat_eq
  rw [FloatPredicates.Constructive.decode_value _ (by simpa using length_eq),
    BitVec.toNat_not, FloatPredicates.Constructive.decode_value bits length_eq]
  have complement := complement_value bits
  rw [length_eq] at complement
  omega

theorem inc_correct (bits : List Bool) (length_eq : bits.length = 64) :
    decode (inc bits) = FloatStep.rawInc (decode bits) := by
  apply BitVec.eq_of_toNat_eq
  rw [FloatPredicates.Constructive.decode_value _ (by simpa [inc_length] using length_eq),
    FloatStep.rawInc_eq, BitVec.toNat_add,
    FloatPredicates.Constructive.decode_value bits length_eq, inc_mod, length_eq]
  rfl

theorem dec_correct (bits : List Bool) (length_eq : bits.length = 64) :
    decode (dec bits) = FloatStep.rawDec (decode bits) := by
  have hc : (bits.map Bool.not).length = 64 := by simpa using length_eq
  unfold dec
  rw [complement_correct (inc (bits.map Bool.not)) (by rw [inc_length]; exact hc),
    inc_correct (bits.map Bool.not) hc, complement_correct bits length_eq]
  rfl

-- Source unequalBit keeps its two raw signed comparisons; field order
-- remains FloatOrder.Constructive.floatLessBit's existing model boundary.
def unequalBit (a b : List Bool) : Bool :=
  CheckedAddition.lessBit (decode a) (decode b) ||
    CheckedAddition.lessBit (decode b) (decode a)

def floatMove (x y : List Bool) : List Bool :=
  if FloatOrder.Constructive.floatLessBit x y ^^ FloatPredicates.Constructive.sign x
  then inc x else dec x

def floatFromZero (y : List Bool) : List Bool :=
  if FloatPredicates.Constructive.floatLogicalNot y then y
  else FloatOrder.Constructive.floatCopysign (inc zeros) y

def floatFromNonzero (x y : List Bool) : List Bool :=
  if unequalBit x y then floatMove x y else x

def floatStep (x y : List Bool) : List Bool :=
  if FloatPredicates.Constructive.floatLogicalNot x
  then floatFromZero y else floatFromNonzero x y

def floatNextafter := FloatOrder.Constructive.floatSelect floatStep

theorem unequal_correct (a b : List Bool) :
    unequalBit a b = (decode a != decode b) := by
  apply Bool.eq_iff_iff.mpr
  simp only [unequalBit, Bool.or_eq_true, CheckedAddition.lessBit_iff,
    bne_iff_ne, ne_eq, ← BitVec.toInt_inj]
  omega

theorem sign_model (a : List Bool) (ha : a.length = 64) :
    FloatPredicates.Constructive.sign a = Extrema.sign (decode a) := by
  rw [FloatPredicates.Constructive.signbit_correct a ha]
  exact BitVec.slt_zero_eq_msb

theorem zero_model (a : List Bool) (ha : a.length = 64) :
    FloatPredicates.Constructive.floatLogicalNot a = FloatStep.isZero (decode a) := by
  simp [FloatPredicates.Constructive.logicalNot_correct a ha,
    FloatPredicates.logicalNot, FloatStep.isZero, bne,
    FloatPredicates.magnitude, Extrema.magnitude]

theorem zeros_decode : decode zeros = (0 : FloatStep.Bits) :=
  FloatPredicates.Constructive.imag_correct []

theorem move_correct (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    decode (floatMove a b) =
      if FloatOrder.floatLessBit (decode a) (decode b) ^^ Extrema.sign (decode a)
      then FloatStep.rawInc (decode a) else FloatStep.rawDec (decode a) := by
  unfold floatMove
  rw [FloatOrder.Constructive.less_correct a b ha hb, sign_model a ha]
  split
  · exact inc_correct a ha
  · exact dec_correct a ha

theorem fromZero_correct (b : List Bool) (hb : b.length = 64) :
    decode (floatFromZero b) =
      if FloatStep.isZero (decode b) then decode b else FloatStep.signedLeast (decode b) := by
  unfold floatFromZero
  rw [zero_model b hb]
  split
  · rfl
  · rw [FloatOrder.Constructive.copysign_correct (inc zeros) b
      (by simp [inc_length, FloatPredicates.Constructive.zeros]) hb,
      inc_correct zeros (by simp [FloatPredicates.Constructive.zeros]),
      zeros_decode, FloatStep.rawInc_eq]
    simp only [FloatOrder.Constructive.copysignBits, FloatStep.signedLeast]
    have one : ((0 + 1 : FloatStep.Bits) &&& 0x7fffffffffffffff) = 1 := by decide
    rw [one, BitVec.or_comm]

theorem step_correct (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    decode (floatStep a b) = FloatStep.nextafter (decode a) (decode b) := by
  unfold floatStep
  rw [zero_model a ha]
  cases za : FloatStep.isZero (decode a) <;> cases zb : FloatStep.isZero (decode b) <;>
    cases equal : decode a == decode b <;>
    simp [za, zb, equal, FloatStep.nextafter, floatFromNonzero, unequal_correct,
      fromZero_correct b hb, move_correct a b ha hb, bne]

theorem nextafter_model (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64)
    (na : Extrema.nan (decode a) = false) (nb : Extrema.nan (decode b) = false) :
    decode (floatNextafter a b) = FloatStep.nextafter (decode a) (decode b) := by
  simp only [floatNextafter, FloatOrder.Constructive.floatSelect,
    FloatOrder.Constructive.isnan_model a ha, FloatOrder.Constructive.isnan_model b hb,
    na, nb, Bool.false_eq_true, ↓reduceIte, step_correct a b ha hb]

theorem move_length (a b : List Bool) (ha : a.length = 64) :
    (floatMove a b).length = 64 := by
  unfold floatMove
  split <;> simpa only [inc_length, dec_length] using ha

theorem step_length (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    (floatStep a b).length = 64 := by
  unfold floatStep floatFromZero floatFromNonzero
  split
  · split
    · exact hb
    · exact FloatOrder.Constructive.copysign_length _ b
        (by simp [inc_length, FloatPredicates.Constructive.zeros])
  · split
    · exact move_length a b ha
    · exact ha

theorem nextafter_length (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64) :
    (floatNextafter a b).length = 64 := by
  unfold floatNextafter FloatOrder.Constructive.floatSelect
  split
  · exact FloatOrder.Constructive.quiet_length a ha
  · split
    · exact FloatOrder.Constructive.quiet_length b hb
    · exact step_length a b ha hb

-- Transfers every non-NaN binary64 pair to the independently stated
-- sign/magnitude reference, immediate numeric adjacency, and output sign.
theorem nextafter_bit_exact (a b : List Bool) (ha : a.length = 64) (hb : b.length = 64)
    (na : Extrema.nan (decode a) = false) (nb : Extrema.nan (decode b) = false) :
    decode (floatNextafter a b) = FloatStep.reference (decode a) (decode b) ∧
    FloatStep.NextAfterSpec (decode a) (decode b) (decode (floatNextafter a b)) ∧
    Extrema.sign (decode (floatNextafter a b)) =
      if FloatStep.mag (decode a) = 0 then Extrema.sign (decode b)
      else Extrema.sign (decode a) := by
  rw [nextafter_model a b ha hb na nb]
  exact FloatStep.nextafter_bit_exact (decode a) (decode b) na nb

end FloatStepLists

#print axioms FloatStepLists.inc_mod
#print axioms FloatStepLists.complement_correct
#print axioms FloatStepLists.inc_correct
#print axioms FloatStepLists.dec_correct
#print axioms FloatStepLists.nextafter_model
#print axioms FloatStepLists.nextafter_length
#print axioms FloatStepLists.nextafter_bit_exact
