import LinkedAdder
import LinkedScalar

/-!
From two encoded Int64 scalar nouns to an empty list on overflow
or a singleton containing the exact sum or difference. The little-endian
atom encoding, sign test and scalar wrapper are all part of the reduction.
-/
namespace LinkedArithmetic
open Bracket Bracket.Term LinkedLists LinkedBits LinkedAdder LinkedScalar CheckedAddition

structure Laws (w : Env) : Prop where
  r_addResult : ∀ x y z, w "addResult" ·ₐ x ·ₐ y ·ₐ z ↠
    w "and" ·ₐ (w "not" ·ₐ (w "xor" ·ₐ x ·ₐ y)) ·ₐ (w "xor" ·ₐ x ·ₐ (w "sign" ·ₐ z))
      ·ₐ w "nil" ·ₐ (w "single" ·ₐ z)
  r_addAtoms : ∀ x y, w "addAtoms" ·ₐ x ·ₐ y ↠
    w "addResult" ·ₐ (w "sign" ·ₐ x) ·ₐ (w "sign" ·ₐ y) ·ₐ
      (w "ripple" ·ₐ x ·ₐ y ·ₐ w "false")
  r_add : w "add" ↠ w "scalarDyad" ·ₐ w "addAtoms"
  r_subtractResult : ∀ x y z, w "subtractResult" ·ₐ x ·ₐ y ·ₐ z ↠
    w "and" ·ₐ (w "xor" ·ₐ x ·ₐ y) ·ₐ (w "xor" ·ₐ x ·ₐ (w "sign" ·ₐ z))
      ·ₐ w "nil" ·ₐ (w "single" ·ₐ z)
  r_subtractAtoms : ∀ x y, w "subtractAtoms" ·ₐ x ·ₐ y ↠
    w "subtractResult" ·ₐ (w "sign" ·ₐ x) ·ₐ (w "sign" ·ₐ y) ·ₐ
      (w "ripple" ·ₐ x ·ₐ (w "map" ·ₐ w "not" ·ₐ y) ·ₐ w "true")
  r_subtract : w "subtract" ↠ w "scalarDyad" ·ₐ w "subtractAtoms"

def word (w : Env) (x : BitVec n) := encodeBits w (bits x)
def int64 (w : Env) (x : BitVec 64) := scalar w (word w x)
def result (w : Env) (r : Option (BitVec 64)) := encode w (r.toList.map (int64 w))

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (s : LinkedSign.Laws w) (a : LinkedAdder.Laws w) (v : LinkedScalar.Laws w) (h : Laws w)
include l b

include s in
theorem sign_word (x : BitVec n) : w "sign" ·ₐ word w x ↠ bit w x.msb := by
  apply Reduces.trans (LinkedSign.sign l b s ((bits x).map (bit w)))
  have get (xs : List Bool) (i : Nat) :
      (xs.map (bit w)).getD i (w "false") = bit w (xs.getD i false) := by
    simp only [List.getD_eq_getElem?_getD, List.getElem?_map]
    cases xs[i]? <;> rfl
  rw [get, List.length_map, bits_length, bits_getD, ← BitVec.msb_eq_getLsbD_last]
  exact .refl _

theorem complement (x : BitVec n) :
    w "map" ·ₐ w "not" ·ₐ word w x ↠ word w (~~~x) := by
  have inv : bits (~~~x) = (bits x).map Bool.not := by
    unfold bits
    rw [List.map_map]
    apply List.map_congr_left
    intro i hi
    simp [List.mem_range.mp hi]
  unfold word
  rw [inv]
  apply Reduces.trans (LinkedLists.map l _ _)
  generalize bits x = xs
  induction xs with
  | nil => exact .refl _
  | cons z zs ih => exact .app (.app (.refl _) (not_reduces b z)) ih

-- Both guards require a changed result sign. Whether the input signs
-- should agree depends on the operation.
include s in
theorem guard (x z : BitVec 64) (test : Term) (risk : Bool)
    (ht : test ↠ bit w risk) :
    w "and" ·ₐ test ·ₐ (w "xor" ·ₐ bit w x.msb ·ₐ (w "sign" ·ₐ word w z))
      ·ₐ w "nil" ·ₐ (w "single" ·ₐ word w z) ↠
    encode w ((if risk && (x.msb ^^ z.msb) then none else some z).toList.map (word w)) := by
  have changeSign := Reduces.trans (.app (.refl _) (sign_word l b s z))
    (xor_reduces b x.msb z.msb)
  have both := Reduces.trans (.app (.app (.refl _) ht) changeSign)
    (and_reduces b risk (x.msb ^^ z.msb))
  apply Reduces.trans (supply_reduces both [w "nil", w "single" ·ₐ word w z])
  apply Reduces.trans (select_bit b _ _ _)
  cases risk && (x.msb ^^ z.msb) with
  | false => exact l.r_single _
  | true => exact .refl _

include a in
theorem subtract_word (x y : BitVec n) :
    w "ripple" ·ₐ word w x ·ₐ (w "map" ·ₐ w "not" ·ₐ word w y) ·ₐ w "true" ↠
      word w (difference x y) :=
  .trans (.app (.app (.refl _) (complement l b y)) (.refl _)) (ripple_words l b a x (~~~y) true)

include s a h

theorem add_atoms (x y : BitVec 64) :
    w "addAtoms" ·ₐ word w x ·ₐ word w y ↠ encode w ((checkedAdd x y).toList.map (word w)) := by
  apply Reduces.trans (h.r_addAtoms _ _)
  apply Reduces.trans (.app (.app (.app (.refl _) (sign_word l b s x)) (sign_word l b s y))
    (ripple_words l b a x y false))
  apply Reduces.trans (h.r_addResult _ _ _)
  exact guard l b s x (ripple x y) _ _
    (.trans (.app (.refl _) (xor_reduces b x.msb y.msb)) (not_reduces b _))

theorem subtract_atoms (x y : BitVec 64) :
    w "subtractAtoms" ·ₐ word w x ·ₐ word w y ↠ encode w ((checkedSub x y).toList.map (word w)) := by
  apply Reduces.trans (h.r_subtractAtoms _ _)
  apply Reduces.trans (.app (.app (.app (.refl _) (sign_word l b s x)) (sign_word l b s y))
    (subtract_word l b a x y))
  apply Reduces.trans (h.r_subtractResult _ _ _)
  exact guard l b s x (difference x y) _ _ (xor_reduces b x.msb y.msb)

include v

theorem add (x y : BitVec 64) :
    w "add" ·ₐ int64 w x ·ₐ int64 w y ↠ result w (checkedAdd x y) := by
  apply Reduces.trans (supply_reduces h.r_add [int64 w x, int64 w y])
  apply Reduces.trans (checked l b s v _ _ _ _ (add_atoms l b s a h x y))
  rw [List.map_map]
  exact .refl _

theorem subtract (x y : BitVec 64) :
    w "subtract" ·ₐ int64 w x ·ₐ int64 w y ↠ result w (checkedSub x y) := by
  apply Reduces.trans (supply_reduces h.r_subtract [int64 w x, int64 w y])
  apply Reduces.trans (checked l b s v _ _ _ _ (subtract_atoms l b s a h x y))
  rw [List.map_map]
  exact .refl _

end LinkedArithmetic

#print axioms LinkedArithmetic.sign_word
#print axioms LinkedArithmetic.complement
#print axioms LinkedArithmetic.guard
#print axioms LinkedArithmetic.subtract_word
#print axioms LinkedArithmetic.add_atoms
#print axioms LinkedArithmetic.subtract_atoms
#print axioms LinkedArithmetic.add
#print axioms LinkedArithmetic.subtract
