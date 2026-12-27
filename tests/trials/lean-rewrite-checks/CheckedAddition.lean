import Init

/-!
Arithmetic model of `constructive/arrays.sk`'s `sumBit`, `carryBit`,
`ripple`, `addResult`, `addAtoms`, `subtractResult`, `subtractAtoms` and `lessBit`.

`BitVec.iunfoldr` visits bit indices 0, ..., width - 1 and threads the carry.
Thus this is a finite, least-significant-bit-first circuit model, using the
same Boolean equations as the SK source. Equal-width inputs are enforced by
the types. The model discards the final carry, as the source does.

These theorems establish arithmetic properties of this model. They do not
verify Scott-list encodings, fixed-point evaluation, SK compilation, the
Mojo implementation, or the representation and shape checks around atoms.
-/
namespace CheckedAddition

def sumBit (a b carry : Bool) : Bool := (a ^^ b) ^^ carry

def carryBit (a b carry : Bool) : Bool :=
  (a && b) || ((a ^^ b) && carry)

theorem full_adder (a b carry : Bool) :
    (sumBit a b carry).toNat + 2 * (carryBit a b carry).toNat =
      a.toNat + b.toNat + carry.toNat := by
  cases a <;> cases b <;> cases carry <;> decide

-- Lean's library circuit uses majority for carry and right-associated XOR.
-- Eight Boolean cases establish that our source equations are identical.
theorem full_adder_eq_adcb (a b carry : Bool) :
    (carryBit a b carry, sumBit a b carry) = BitVec.adcb a b carry := by
  cases a <;> cases b <;> cases carry <;> rfl

def rippleWithCarry (x y : BitVec width) (carry : Bool) : Bool × BitVec width :=
  BitVec.iunfoldr (fun (i : Fin width) c =>
    (carryBit (x.getLsbD i) (y.getLsbD i) c,
     sumBit (x.getLsbD i) (y.getLsbD i) c)) carry

theorem rippleWithCarry_eq_adc (x y : BitVec width) (carry : Bool) :
    rippleWithCarry x y carry = BitVec.adc x y carry := by
  simp only [rippleWithCarry, full_adder_eq_adcb, BitVec.adc]

theorem rippleWithCarry_spec (x y : BitVec width) (carry : Bool) :
    rippleWithCarry x y carry =
      (BitVec.carry width x y carry,
       x + y + (BitVec.ofBool carry).setWidth width) := by
  rw [rippleWithCarry_eq_adc, BitVec.adc_spec]

def ripple (x y : BitVec width) : BitVec width :=
  (rippleWithCarry x y false).snd

theorem ripple_eq_add (x y : BitVec width) : ripple x y = x + y := by
  simp [ripple, rippleWithCarry_spec]

-- All bit widths, including zero: dropping carry is addition modulo 2^width.
theorem ripple_mod (x y : BitVec width) :
    (ripple x y).toNat = (x.toNat + y.toNat) % 2 ^ width := by
  rw [ripple_eq_add, BitVec.toNat_add]

def overflowGuard (x y result : BitVec width) : Bool :=
  !(x.msb ^^ y.msb) && (x.msb ^^ result.msb)

theorem overflowGuard_eq_saddOverflow (x y : BitVec width) :
    overflowGuard x y (ripple x y) = x.saddOverflow y := by
  rw [BitVec.saddOverflow_eq]
  unfold overflowGuard
  rw [ripple_eq_add]
  cases x.msb <;> cases y.msb <;> cases (x + y).msb <;> rfl

-- The equal-sign/changed-sign test is exactly signed out-of-range detection.
theorem overflowGuard_iff_out_of_range (x y : BitVec width) :
    overflowGuard x y (ripple x y) = true ↔
      x.toInt + y.toInt < -(2 ^ (width - 1)) ∨
      2 ^ (width - 1) ≤ x.toInt + y.toInt := by
  rw [overflowGuard_eq_saddOverflow]
  simp [BitVec.saddOverflow, or_comm]

-- `Option` models the source's [] failure / [bits] success convention.
def checkedAdd (x y : BitVec 64) : Option (BitVec 64) :=
  let result := ripple x y
  if overflowGuard x y result then none else some result

theorem checkedAdd_none_iff (x y : BitVec 64) :
    checkedAdd x y = none ↔
      x.toInt + y.toInt < -(2 ^ 63) ∨
      2 ^ 63 ≤ x.toInt + y.toInt := by
  change (if overflowGuard x y (ripple x y) then none else some (ripple x y)) = none ↔ _
  rw [← overflowGuard_iff_out_of_range x y]
  cases overflowGuard x y (ripple x y) <;> simp

theorem checkedAdd_success_exact (x y result : BitVec 64)
    (success : checkedAdd x y = some result) :
    result.toInt = x.toInt + y.toInt := by
  change (if overflowGuard x y (ripple x y) then none else some (ripple x y)) =
    some result at success
  split at success
  next => contradiction
  next safe =>
    have result_eq : ripple x y = result := Option.some.inj success
    rw [← result_eq, ripple_eq_add]
    apply BitVec.toInt_add_of_not_saddOverflow
    simpa only [overflowGuard_eq_saddOverflow] using safe

-- Complement the subtrahend and start with carry one. Taking a checked
-- negation first would reject, for example, Int.MIN minus Int.MIN.
def difference (x y : BitVec width) : BitVec width :=
  (rippleWithCarry x (~~~y) true).snd

theorem difference_eq_sub (x y : BitVec width) : difference x y = x - y := by
  simp only [difference, rippleWithCarry_spec, BitVec.sub_eq_add_neg,
    BitVec.neg_eq_not_add, BitVec.add_assoc]
  simp
  apply BitVec.eq_of_toNat_eq
  simp [BitVec.toNat_setWidth]

def subOverflowGuard (x y result : BitVec width) : Bool :=
  (x.msb ^^ y.msb) && (x.msb ^^ result.msb)

theorem subOverflowGuard_eq_ssubOverflow (x y : BitVec width) :
    subOverflowGuard x y (difference x y) = x.ssubOverflow y := by
  rw [BitVec.ssubOverflow_eq, difference_eq_sub]
  unfold subOverflowGuard
  cases x.msb <;> cases y.msb <;> cases (x - y).msb <;> rfl

def checkedSub (x y : BitVec 64) : Option (BitVec 64) :=
  let result := difference x y
  if subOverflowGuard x y result then none else some result

theorem checkedSub_none_iff (x y : BitVec 64) :
    checkedSub x y = none ↔
      x.toInt - y.toInt < -(2 ^ 63) ∨ 2 ^ 63 ≤ x.toInt - y.toInt := by
  simp [checkedSub, subOverflowGuard_eq_ssubOverflow, BitVec.ssubOverflow]
  omega

theorem checkedSub_success_exact (x y result : BitVec 64)
    (success : checkedSub x y = some result) :
    result.toInt = x.toInt - y.toInt := by
  simp only [checkedSub, subOverflowGuard_eq_ssubOverflow] at success
  rw [difference_eq_sub] at success
  split at success
  next => contradiction
  next safe =>
    rw [← Option.some.inj success]
    exact BitVec.toInt_sub_of_not_ssubOverflow safe

theorem negation_rejects_only_min (y : BitVec 64) :
    checkedSub 0 y = none ↔ y.toInt = -(2 ^ 63) := by
  rw [checkedSub_none_iff]
  have lo := BitVec.le_toInt y
  have hi : y.toInt < 2 ^ (64 - 1) := BitVec.toInt_lt
  simp at lo hi ⊢
  omega

theorem decrement_rejects_only_min (y : BitVec 64) :
    checkedSub y 1 = none ↔ y.toInt = -(2 ^ 63) := by
  rw [checkedSub_none_iff]
  have lo := BitVec.le_toInt y
  have hi : y.toInt < 2 ^ (64 - 1) := BitVec.toInt_lt
  simp at lo hi ⊢
  omega

-- A sign difference determines order immediately. Only equal signs need
-- the ripple result, and then subtraction cannot overflow.
def lessBit (x y : BitVec width) : Bool :=
  if x.msb ^^ y.msb then x.msb else (difference x y).msb

theorem lessBit_iff (x y : BitVec width) :
    lessBit x y = true ↔ x.toInt < y.toInt := by
  unfold lessBit
  by_cases h : x.msb = y.msb
  · have safe : ¬ x.ssubOverflow y := by
      rw [← subOverflowGuard_eq_ssubOverflow]
      simp [subOverflowGuard, h]
    simp [h, difference_eq_sub, BitVec.msb_eq_toInt,
      BitVec.toInt_sub_of_not_ssubOverflow safe]
    <;> omega
  · cases hx : x.msb <;> cases hy : y.msb <;> simp [hx, hy] at h ⊢
    · have := BitVec.toInt_nonneg_of_msb_false hx
      have := BitVec.toInt_neg_of_msb_true hy
      omega
    · have := BitVec.toInt_neg_of_msb_true hx
      have := BitVec.toInt_nonneg_of_msb_false hy
      omega

-- Swap the arguments, complement a decision, or test both directions.
theorem comparisons_exact (x y : BitVec width) :
    (lessBit y x = true ↔ x.toInt > y.toInt) ∧
    ((!lessBit y x) = true ↔ x.toInt ≤ y.toInt) ∧
    ((!lessBit x y) = true ↔ x.toInt ≥ y.toInt) ∧
    ((lessBit x y || lessBit y x) = true ↔ x.toInt ≠ y.toInt) ∧
    ((!(lessBit x y || lessBit y x)) = true ↔ x.toInt = y.toInt) := by
  have xy := lessBit_iff x y
  have yx := lessBit_iff y x
  cases h : lessBit x y <;> cases k : lessBit y x <;>
    simp [h, k] at xy yx ⊢ <;> omega

theorem minimum_exact (x y : BitVec width) :
    (if lessBit x y then x else y).toInt = min x.toInt y.toInt := by
  split <;> rename_i h <;> rw [lessBit_iff] at h <;> omega

theorem maximum_exact (x y : BitVec width) :
    (if lessBit x y then y else x).toInt = max x.toInt y.toInt := by
  split <;> rename_i h <;> rw [lessBit_iff] at h <;> omega

end CheckedAddition

#print axioms CheckedAddition.full_adder
#print axioms CheckedAddition.rippleWithCarry_spec
#print axioms CheckedAddition.ripple_mod
#print axioms CheckedAddition.overflowGuard_iff_out_of_range
#print axioms CheckedAddition.checkedAdd_none_iff
#print axioms CheckedAddition.checkedAdd_success_exact
#print axioms CheckedAddition.difference_eq_sub
#print axioms CheckedAddition.checkedSub_none_iff
#print axioms CheckedAddition.checkedSub_success_exact
#print axioms CheckedAddition.negation_rejects_only_min
#print axioms CheckedAddition.decrement_rejects_only_min
#print axioms CheckedAddition.lessBit_iff
#print axioms CheckedAddition.comparisons_exact
#print axioms CheckedAddition.minimum_exact
#print axioms CheckedAddition.maximum_exact
