import TypedNegation
import CheckedAddition

/-!
Ordinary negation from subtraction and copysign.
  right numpy.copysign ((0 bind minus) of (1.0 bind numpy.copysign))

Subtraction receives only a signed unit. The two subtraction facts below
are explicit theorem parameters. No other floating subtraction laws are
needed. The outer copysign uses the TypedNegation model, preserving every
magnitude bit (including quiet/signaling NaN payloads). Native operation
refinement, signaling behavior, dtype/shape dispatch and evaluation order remain
outside this proof. Int64 uses the existing checked-subtraction model. Bool
embeds as 0 or 1 and returns Int64. Diagnostics use symbolic names.
Runtime diagnostic strings and error interception require separate tests.
-/
namespace NegateCopysign
open TypedNegation

def copySign (magnitude sign : Bits) : Bits :=
  (magnitude &&& magnitudeMask) ||| (sign &&& signMask)

structure UnitSubtractionLaws (subtract : Bits → Bits → Bits) : Prop where
  positive : subtract positiveZero positiveOne = negativeOne
  negative : subtract positiveZero negativeOne = positiveOne

def floatNegate (subtract : Bits → Bits → Bits) (x : Bits) : Bits :=
  copySign x (subtract positiveZero (copySignOne x))

private theorem unit_subtraction (subtract : Bits → Bits → Bits)
    (laws : UnitSubtractionLaws subtract) (x : Bits) :
    subtract positiveZero (copySignOne x) = floatNegBody (copySignOne x) := by
  rw [copySignOne_decoded]
  cases decodedSign x
  · simp only [Bool.false_eq_true, ite_false, laws.positive]
    decide
  · simp only [ite_true, laws.negative]
    decide

theorem float_negate_body (subtract : Bits → Bits → Bits)
    (laws : UnitSubtractionLaws subtract) (x : Bits) :
    floatNegate subtract x = floatNegBody x := by
  rw [floatNegate, unit_subtraction subtract laws]
  have masks : magnitudeMask = ~~~signMask := by decide
  simp only [copySign, copySignOne, floatNegBody, masks]
  apply BitVec.eq_of_getElem_eq
  intro i hi
  simp only [BitVec.getElem_or, BitVec.getElem_and, BitVec.getElem_xor,
    BitVec.getElem_not]
  cases x[i] <;> cases positiveOne[i] <;> cases signMask[i] <;> rfl

theorem float_negate_reference (subtract : Bits → Bits → Bits)
    (laws : UnitSubtractionLaws subtract) (x : Bits) :
    floatNegate subtract x = floatNegReference x :=
  (float_negate_body subtract laws x).trans (float_neg_body x)

-- Checked Int64 negation rejects only MIN.
def checkedIntNegate (x : Bits) : Option Bits :=
  if x.toInt = -(2 ^ 63) then none else some (-x)

theorem checked_int_zero_sub (x : Bits) :
    CheckedAddition.checkedSub 0 x = checkedIntNegate x := by
  unfold checkedIntNegate
  split
  next isMin => exact (CheckedAddition.negation_rejects_only_min x).2 isMin
  next notMin =>
    have safe : CheckedAddition.checkedSub 0 x ≠ none := by
      intro failed
      exact notMin ((CheckedAddition.negation_rejects_only_min x).1 failed)
    unfold CheckedAddition.checkedSub at safe ⊢
    dsimp only at safe ⊢
    split at safe
    · exact False.elim (safe rfl)
    · rename_i guard
      rw [ite_eq_right guard, CheckedAddition.difference_eq_sub]
      change some (0#64 - x) = some (-x)
      rw [BitVec.zero_sub]

def boolInt (x : Bool) : Bits := if x then 1 else 0

theorem checked_bool_zero_sub (x : Bool) :
    CheckedAddition.checkedSub 0 (boolInt x) = some (-(boolInt x)) := by
  rw [checked_int_zero_sub]
  cases x <;> decide

inductive Diagnostic where
  | subtractionOverflow
  | negationOverflow
  deriving DecidableEq

def nameFailure (error : Diagnostic) : Option Bits → Except Diagnostic Bits
  | none => .error error
  | some x => .ok x

def asNegationDiagnostic : Diagnostic → Diagnostic
  | .subtractionOverflow => .negationOverflow
  | .negationOverflow => .negationOverflow

theorem checked_int_named_diagnostic (x : Bits) :
    (nameFailure .subtractionOverflow (CheckedAddition.checkedSub 0 x)).mapError
        asNegationDiagnostic =
      nameFailure .negationOverflow (checkedIntNegate x) := by
  rw [checked_int_zero_sub]
  cases checkedIntNegate x <;> rfl

theorem checked_int_min_diagnostic :
    (nameFailure .subtractionOverflow
        (CheckedAddition.checkedSub 0 (BitVec.intMin 64))).mapError
        asNegationDiagnostic = .error .negationOverflow := by
  rw [checked_int_named_diagnostic]
  rfl

end NegateCopysign

#print axioms NegateCopysign.float_negate_body
#print axioms NegateCopysign.float_negate_reference
#print axioms NegateCopysign.checked_int_zero_sub
#print axioms NegateCopysign.checked_bool_zero_sub
#print axioms NegateCopysign.checked_int_named_diagnostic
#print axioms NegateCopysign.checked_int_min_diagnostic
