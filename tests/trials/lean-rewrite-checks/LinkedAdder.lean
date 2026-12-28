import LinkedLists
import LinkedBits

/-!
The finite little-endian ripple adder in arrays.sk, under its saturated
source equations. The reduction theorem is about compatible SK trees.
The list result is identified with CheckedAddition.rippleWithCarry; the
final carry is deliberately discarded, including for zero-width inputs.
-/
namespace LinkedAdder
open Bracket Bracket.Term

structure Laws (w : Env) : Prop where
  r_addY : ∀ recur a xs carry b ys, w "addY" ·ₐ recur ·ₐ a ·ₐ xs ·ₐ carry ·ₐ b ·ₐ ys ↠
    w "cons" ·ₐ (w "sumBit" ·ₐ a ·ₐ b ·ₐ carry) ·ₐ
      (recur ·ₐ xs ·ₐ ys ·ₐ (w "carryBit" ·ₐ a ·ₐ b ·ₐ carry))
  r_addX : ∀ recur ys carry a xs, w "addX" ·ₐ recur ·ₐ ys ·ₐ carry ·ₐ a ·ₐ xs ↠
    ys ·ₐ w "nil" ·ₐ (w "addY" ·ₐ recur ·ₐ a ·ₐ xs ·ₐ carry)
  r_addBody : ∀ recur xs ys carry, w "addBody" ·ₐ recur ·ₐ xs ·ₐ ys ·ₐ carry ↠
    xs ·ₐ w "nil" ·ₐ (w "addX" ·ₐ recur ·ₐ ys ·ₐ carry)
  r_ripple : w "ripple" ↠ w "fix" ·ₐ w "addBody"

def encodeBits (w : Env) (xs : List Bool) : Term :=
  LinkedLists.encode w (xs.map (LinkedBits.bit w))

def rippleList : List Bool → List Bool → Bool → List Bool
  | a :: xs, b :: ys, carry =>
      CheckedAddition.sumBit a b carry ::
        rippleList xs ys (CheckedAddition.carryBit a b carry)
  | _, _, _ => []

theorem rippleList_length (xs ys : List Bool) (carry : Bool)
    (same : xs.length = ys.length) : (rippleList xs ys carry).length = xs.length := by
  induction xs generalizing ys carry with
  | nil => rfl
  | cons x xs ih =>
    cases ys with
    | nil => simp at same
    | cons y ys =>
      simpa only [rippleList, List.length_cons, Nat.succ.injEq] using
        ih ys (CheckedAddition.carryBit x y carry) (Nat.succ.inj same)

/-- Canonical low-bit-first list of a fixed-width word. -/
def bits (x : BitVec n) : List Bool := (List.range n).map x.getLsbD

@[simp] theorem bits_length (x : BitVec n) : (bits x).length = n := by simp [bits]

@[simp] theorem bits_getD (x : BitVec n) (i : Nat) :
    (bits x).getD i false = x.getLsbD i := by
  by_cases hi : i < n
  · simp [bits, List.getD_eq_getElem?_getD, List.getElem?_range hi]
  · have hn : n ≤ i := Nat.le_of_not_lt hi
    have hr : (List.range n)[i]? = none := List.getElem?_eq_none (by simpa using hn)
    simp [bits, List.getD_eq_getElem?_getD, hr, BitVec.getLsbD_of_ge x i hn]

variable {w : Env} (h : LinkedLists.Laws w) (b : LinkedBits.Laws w) (a : Laws w)

include h b a in
theorem loop_ripple (xs ys : List Bool) (carry : Bool)
    (same : xs.length = ys.length) :
    LinkedLists.loop w (w "addBody") ·ₐ encodeBits w xs ·ₐ encodeBits w ys ·ₐ
      LinkedBits.bit w carry ↠ encodeBits w (rippleList xs ys carry) := by
  induction xs generalizing ys carry with
  | nil =>
    exact .trans
      (supply_reduces (LinkedLists.unfold_loop h (w "addBody"))
        [encodeBits w [], encodeBits w ys, LinkedBits.bit w carry])
      (.trans (a.r_addBody _ _ _ _) (h.r_nil _ _))
  | cons x xs ih =>
    cases ys with
    | nil => simp at same
    | cons y ys =>
      have tailSame : xs.length = ys.length := Nat.succ.inj same
      apply Reduces.trans
        (supply_reduces (LinkedLists.unfold_loop h (w "addBody"))
          [encodeBits w (x :: xs), encodeBits w (y :: ys), LinkedBits.bit w carry])
      apply Reduces.trans (a.r_addBody _ _ _ _)
      apply Reduces.trans (h.r_cons _ _ _ _)
      apply Reduces.trans (a.r_addX _ _ _ _ _)
      apply Reduces.trans (h.r_cons _ _ _ _)
      apply Reduces.trans (a.r_addY _ _ _ _ _ _)
      exact .app (.app (.refl _) (LinkedBits.sumBit_reduces b x y carry))
        (.trans (.app (.refl _) (LinkedBits.carryBit_reduces b x y carry))
          (ih ys (CheckedAddition.carryBit x y carry) tailSame))

include h b a in
theorem ripple_reduces (xs ys : List Bool) (carry : Bool)
    (same : xs.length = ys.length) :
    w "ripple" ·ₐ encodeBits w xs ·ₐ encodeBits w ys ·ₐ LinkedBits.bit w carry ↠
      encodeBits w (rippleList xs ys carry) :=
  .trans (supply_reduces (.trans a.r_ripple (h.r_fix _))
    [encodeBits w xs, encodeBits w ys, LinkedBits.bit w carry])
    (loop_ripple h b a xs ys carry same)

/-- Carry after consuming the first `n` low bits. -/
def carryAt : List Bool → List Bool → Bool → Nat → Bool
  | _, _, carry, 0 => carry
  | a :: xs, b :: ys, carry, n + 1 =>
      carryAt xs ys (CheckedAddition.carryBit a b carry) n
  | _, _, carry, _ => carry

theorem cell (xs ys : List Bool) (carry : Bool)
    (same : xs.length = ys.length) (i : Nat) (bound : i < xs.length) :
    carryAt xs ys carry (i + 1) =
      CheckedAddition.carryBit (xs.getD i false) (ys.getD i false)
        (carryAt xs ys carry i) ∧
    (rippleList xs ys carry).getD i false =
      CheckedAddition.sumBit (xs.getD i false) (ys.getD i false)
        (carryAt xs ys carry i) := by
  induction xs generalizing ys carry i with
  | nil => simp at bound
  | cons x xs ih =>
    cases ys with
    | nil => simp at same
    | cons y ys =>
      cases i with
      | zero => simp [carryAt, rippleList]
      | succ i =>
        simpa [carryAt, rippleList] using
          ih ys (CheckedAddition.carryBit x y carry) (Nat.succ.inj same) i
            (Nat.lt_of_succ_lt_succ bound)

theorem word_model (x y : BitVec n) (carry : Bool) :
    (CheckedAddition.rippleWithCarry x y carry).snd =
      (BitVec.ofBoolListLE (rippleList (bits x) (bits y) carry)).setWidth n := by
  unfold CheckedAddition.rippleWithCarry
  apply BitVec.iunfoldr_replace_snd (carryAt (bits x) (bits y) carry) _ carry
    (by simp [carryAt])
  intro i
  have hc := cell (bits x) (bits y) carry (by simp) i.val (by simp)
  apply Prod.ext
  · simpa only [bits_getD] using hc.1.symm
  · simpa only [← BitVec.getLsbD_eq_getElem, BitVec.getLsbD_setWidth,
      BitVec.getLsbD_ofBoolListLE, i.isLt, decide_true, Bool.true_and,
      bits_getD] using hc.2.symm

theorem rippleList_words (x y : BitVec n) (carry : Bool) :
    rippleList (bits x) (bits y) carry =
      bits (CheckedAddition.rippleWithCarry x y carry).snd := by
  have same : (bits x).length = (bits y).length := by simp
  apply List.ext_getElem
  · simp [rippleList_length _ _ _ same]
  · intro i hi hj
    have hn : i < n := by simpa using hj
    have hm := congrArg (fun v : BitVec n => v.getLsbD i) (word_model x y carry)
    have hm' : (rippleList (bits x) (bits y) carry).getD i false =
        (CheckedAddition.rippleWithCarry x y carry).snd.getLsbD i := by
      simpa only [BitVec.getLsbD_setWidth, BitVec.getLsbD_ofBoolListLE, hn,
        decide_true, Bool.true_and] using hm.symm
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hi] at hm'
    simpa only [Option.getD_some, bits, List.getElem_map, List.getElem_range] using hm'

include h b a in
theorem ripple_words (x y : BitVec n) (carry : Bool) :
    w "ripple" ·ₐ encodeBits w (bits x) ·ₐ encodeBits w (bits y) ·ₐ LinkedBits.bit w carry ↠
      encodeBits w (bits (CheckedAddition.rippleWithCarry x y carry).snd) := by
  rw [← rippleList_words]
  exact ripple_reduces h b a (bits x) (bits y) carry (by simp)

end LinkedAdder

#print axioms LinkedAdder.loop_ripple
#print axioms LinkedAdder.ripple_reduces
#print axioms LinkedAdder.cell
#print axioms LinkedAdder.rippleList_words
#print axioms LinkedAdder.ripple_words
