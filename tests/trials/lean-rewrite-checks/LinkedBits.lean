import Bracket
import CheckedAddition

/-!
Boolean selectors and full-adder cells linked to the saturated source
equations of `constructive/arrays.sk`. `Laws` is the explicit graph-link
boundary: each field is the unsimplified source equation, with arguments in
source order. Instantiating these laws for compiled graphs is a separate
obligation.

The conclusions describe compatible SK tree reduction. They do not assert
an evaluation strategy, a reduction budget, memoization behavior, Scott-list
behavior, or correctness of the Mojo implementation.
-/
namespace LinkedBits

open Bracket Bracket.Term

structure Laws (w : Env) : Prop where
  r_true : w "true" ↠ K
  r_false : ∀ a b : Term, w "false" ·ₐ a ·ₐ b ↠ b
  r_nand : ∀ a b : Term,
    w "nand" ·ₐ a ·ₐ b ↠ a ·ₐ (b ·ₐ w "false" ·ₐ w "true") ·ₐ w "true"
  r_not : ∀ a : Term, w "not" ·ₐ a ↠ w "nand" ·ₐ a ·ₐ a
  r_or : ∀ a b : Term, w "or" ·ₐ a ·ₐ b ↠ a ·ₐ w "true" ·ₐ b
  r_and : ∀ a b : Term, w "and" ·ₐ a ·ₐ b ↠ a ·ₐ b ·ₐ w "false"
  r_xor : ∀ a b : Term, w "xor" ·ₐ a ·ₐ b ↠ a ·ₐ (w "not" ·ₐ b) ·ₐ b
  r_sumBit : ∀ a b carry : Term,
    w "sumBit" ·ₐ a ·ₐ b ·ₐ carry ↠ w "xor" ·ₐ (w "xor" ·ₐ a ·ₐ b) ·ₐ carry
  r_carryBit : ∀ a b carry : Term,
    w "carryBit" ·ₐ a ·ₐ b ·ₐ carry ↠
      w "or" ·ₐ (w "and" ·ₐ a ·ₐ b) ·ₐ (w "and" ·ₐ (w "xor" ·ₐ a ·ₐ b) ·ₐ carry)

/-- Use the actual environment's Boolean selector graphs as the bit encoding. -/
def bit (w : Env) (b : Bool) : Term := if b then w "true" else w "false"

theorem select_bit {w : Env} (laws : Laws w) (b : Bool) (yes no : Term) :
    bit w b ·ₐ yes ·ₐ no ↠ if b then yes else no := by
  cases b with
  | false => exact laws.r_false yes no
  | true =>
    exact .trans (.app (.app laws.r_true (.refl yes)) (.refl no)) (.k yes no)

theorem nand_reduces {w : Env} (laws : Laws w) (a b : Bool) :
    w "nand" ·ₐ bit w a ·ₐ bit w b ↠ bit w (!(a && b)) := by
  apply Reduces.trans (laws.r_nand (bit w a) (bit w b))
  cases a <;> cases b
  · exact select_bit laws false _ _
  · exact select_bit laws false _ _
  · exact .trans (select_bit laws true _ _) (select_bit laws false _ _)
  · exact .trans (select_bit laws true _ _) (select_bit laws true _ _)

theorem not_reduces {w : Env} (laws : Laws w) (a : Bool) :
    w "not" ·ₐ bit w a ↠ bit w (!a) := by
  apply Reduces.trans (laws.r_not (bit w a))
  simpa using nand_reduces laws a a

theorem or_reduces {w : Env} (laws : Laws w) (a b : Bool) :
    w "or" ·ₐ bit w a ·ₐ bit w b ↠ bit w (a || b) := by
  apply Reduces.trans (laws.r_or (bit w a) (bit w b))
  cases a <;> exact select_bit laws _ _ _

theorem and_reduces {w : Env} (laws : Laws w) (a b : Bool) :
    w "and" ·ₐ bit w a ·ₐ bit w b ↠ bit w (a && b) := by
  apply Reduces.trans (laws.r_and (bit w a) (bit w b))
  cases a <;> exact select_bit laws _ _ _

theorem xor_reduces {w : Env} (laws : Laws w) (a b : Bool) :
    w "xor" ·ₐ bit w a ·ₐ bit w b ↠ bit w (a ^^ b) := by
  apply Reduces.trans (laws.r_xor (bit w a) (bit w b))
  cases a with
  | false => cases b <;> exact select_bit laws false _ _
  | true =>
    cases b <;> exact .trans (select_bit laws true _ _) (not_reduces laws _)

theorem sumBit_reduces {w : Env} (laws : Laws w) (a b carry : Bool) :
    w "sumBit" ·ₐ bit w a ·ₐ bit w b ·ₐ bit w carry ↠
      bit w (CheckedAddition.sumBit a b carry) := by
  apply Reduces.trans (laws.r_sumBit (bit w a) (bit w b) (bit w carry))
  apply Reduces.trans
    (.app (.app (.refl _) (xor_reduces laws a b)) (.refl _))
  exact xor_reduces laws (a ^^ b) carry

theorem carryBit_reduces {w : Env} (laws : Laws w) (a b carry : Bool) :
    w "carryBit" ·ₐ bit w a ·ₐ bit w b ·ₐ bit w carry ↠
      bit w (CheckedAddition.carryBit a b carry) := by
  apply Reduces.trans (laws.r_carryBit (bit w a) (bit w b) (bit w carry))
  apply Reduces.trans
    (.app (.app (.refl _) (and_reduces laws a b))
      (.trans (.app (.app (.refl _) (xor_reduces laws a b)) (.refl _))
        (and_reduces laws (a ^^ b) carry)))
  exact or_reduces laws (a && b) ((a ^^ b) && carry)

/-- The two linked outputs satisfy the arithmetic full-adder equation. -/
theorem full_adder_reduces {w : Env} (laws : Laws w) (a b carry : Bool) :
    (w "sumBit" ·ₐ bit w a ·ₐ bit w b ·ₐ bit w carry ↠
      bit w (CheckedAddition.sumBit a b carry)) ∧
    (w "carryBit" ·ₐ bit w a ·ₐ bit w b ·ₐ bit w carry ↠
      bit w (CheckedAddition.carryBit a b carry)) ∧
    (CheckedAddition.sumBit a b carry).toNat +
      2 * (CheckedAddition.carryBit a b carry).toNat =
      a.toNat + b.toNat + carry.toNat := by
  exact ⟨sumBit_reduces laws a b carry, carryBit_reduces laws a b carry,
    CheckedAddition.full_adder a b carry⟩

end LinkedBits

#print axioms LinkedBits.select_bit
#print axioms LinkedBits.nand_reduces
#print axioms LinkedBits.not_reduces
#print axioms LinkedBits.or_reduces
#print axioms LinkedBits.and_reduces
#print axioms LinkedBits.xor_reduces
#print axioms LinkedBits.sumBit_reduces
#print axioms LinkedBits.carryBit_reduces
#print axioms LinkedBits.full_adder_reduces
