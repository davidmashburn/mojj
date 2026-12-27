import Init

/-!
Arithmetic model of `constructive/arrays.sk`'s `sumBit`, `carryBit`,
`ripple`, `addResult`, and `addAtoms`.

`BitVec.iunfoldr` visits bit indices 0, ..., width - 1 and threads the carry.
Thus this is a finite, least-significant-bit-first circuit model, using the
same Boolean equations as the SK source. Equal-width inputs are enforced by
the types; `ripple` discards the final carry, as the source does.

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

end CheckedAddition

#print axioms CheckedAddition.full_adder
#print axioms CheckedAddition.rippleWithCarry_spec
#print axioms CheckedAddition.ripple_mod
#print axioms CheckedAddition.overflowGuard_iff_out_of_range
#print axioms CheckedAddition.checkedAdd_none_iff
#print axioms CheckedAddition.checkedAdd_success_exact
