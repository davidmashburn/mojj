import LinkedExtent

/-!
A right fold may fail even when the final mathematical sum fits.
Exactly the nonempty suffix sums have to fit in signed 64 bits.
-/
namespace LinkedSum
open Bracket Bracket.Term LinkedLists LinkedBits LinkedScalar LinkedArithmetic CheckedAddition

def total (xs : List (BitVec 64)) : Int := (xs.map BitVec.toInt).sum

def safe : List (BitVec 64) → Prop
  | [] => True
  | x :: xs => safe xs ∧ -(2^63) ≤ total (x :: xs) ∧ total (x :: xs) < 2^63

def step (x : BitVec 64) (later : Option (BitVec 64)) := later.bind (checkedAdd x)

def sum (xs : List (BitVec 64)) := xs.foldr step (some 0)

theorem spec (xs : List (BitVec 64)) :
    match sum xs with
    | none => ¬ safe xs
    | some z => safe xs ∧ z.toInt = total xs := by
  induction xs with
  | nil => simp [sum, total, safe]
  | cons x xs ih =>
    have splitSum : sum (x :: xs) = step x (sum xs) := rfl
    have splitTotal : total (x :: xs) = x.toInt + total xs := by simp [total]
    rw [splitSum, safe, splitTotal]
    cases tail : sum xs with
    | none =>
      rw [tail] at ih
      exact fun valid => ih valid.1
    | some z =>
      rw [tail] at ih
      obtain ⟨ok, hz⟩ := ih
      rw [← hz]
      change match checkedAdd x z with
        | none => _
        | some _ => _
      have overflow := checkedAdd_none_iff x z
      cases e : checkedAdd x z with
      | none =>
        have bad := overflow.mp e
        simp only
        omega
      | some y =>
        have good : ¬ (x.toInt + z.toInt < -(2^63) ∨ 2^63 ≤ x.toInt + z.toInt) := by
          rw [← overflow, e]
          simp
        exact ⟨⟨ok, by omega, by omega⟩, checkedAdd_success_exact _ _ _ e⟩

structure Laws (w : Env) : Prop where
  r_vectorTail : ∀ n rest, w "vectorTail" ·ₐ n ·ₐ rest ↠ w "isNil" ·ₐ rest
  r_isVector : ∀ dims, w "isVector" ·ₐ dims ↠ dims ·ₐ w "false" ·ₐ w "vectorTail"
  r_sumValue : ∀ x y xs, w "sumValue" ·ₐ x ·ₐ y ·ₐ xs ↠ w "addAtoms" ·ₐ x ·ₐ y
  r_sumStep : ∀ x r, w "sumStep" ·ₐ x ·ₐ r ↠ r ·ₐ w "nil" ·ₐ (w "sumValue" ·ₐ x)
  r_sumOf : ∀ t d xs, w "sumOf" ·ₐ t ·ₐ d ·ₐ xs ↠
    w "and" ·ₐ (w "isNil" ·ₐ t) ·ₐ (w "isVector" ·ₐ d) ·ₐ
      (w "map" ·ₐ w "scalar" ·ₐ (w "fold" ·ₐ w "sumStep" ·ₐ (w "single" ·ₐ w "zeros") ·ₐ xs))
      ·ₐ w "nil"
  r_sum : ∀ y, w "sum" ·ₐ y ↠ y ·ₐ w "sumOf"

def vector (w : Env) (xs : List (BitVec 64)) :=
  noun w (unary w 0) [xs.length] (xs.map (word w))

def partialSum (w : Env) (r : Option (BitVec 64)) := encode w (r.toList.map (word w))

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (s : LinkedSign.Laws w) (a : LinkedAdder.Laws w) (v : LinkedScalar.Laws w)
  (h : LinkedArithmetic.Laws w) (e : LinkedExtent.Laws w) (u : Laws w)

include l b s u

theorem valid (n : Nat) :
    w "and" ·ₐ (w "isNil" ·ₐ unary w 0) ·ₐ (w "isVector" ·ₐ encode w [unary w n]) ↠ bit w true := by
  have empty := LinkedSign.empty l s []
  have rank : w "isVector" ·ₐ encode w [unary w n] ↠ bit w true :=
    .trans (u.r_isVector _) (.trans (l.r_cons _ _ _ _) (.trans (u.r_vectorTail _ _) empty))
  exact .trans (.app (.app (.refl _) empty) rank) (and_reduces b true true)

include a h

theorem reduce_step (x : BitVec 64) (later : Option (BitVec 64)) :
    w "sumStep" ·ₐ word w x ·ₐ partialSum w later ↠ partialSum w (step x later) := by
  apply Reduces.trans (u.r_sumStep _ _)
  cases later with
  | none => exact l.r_nil _ _
  | some y =>
    exact .trans (l.r_cons _ _ _ _) (.trans (u.r_sumValue _ _ _) (add_atoms l b s a h x y))

include e

theorem reduce_fold (xs : List (BitVec 64)) :
    w "fold" ·ₐ w "sumStep" ·ₐ (w "single" ·ₐ w "zeros") ·ₐ encode w (xs.map (word w)) ↠
      partialSum w (sum xs) := by
  apply Reduces.trans (LinkedLists.fold l _ _ _)
  induction xs with
  | nil => exact .trans (.app (.refl _) (LinkedExtent.zeros l e)) (l.r_single _)
  | cons x xs ih => exact .trans (.app (.refl _) ih) (reduce_step l b s a h u x (sum xs))

include v

theorem reduce_sum (xs : List (BitVec 64)) :
    w "sum" ·ₐ vector w xs ↠ result w (sum xs) := by
  apply Reduces.trans (u.r_sum _)
  apply Reduces.trans (l.r_noun _ _ _ _)
  apply Reduces.trans (u.r_sumOf _ _ _)
  apply Reduces.trans (.app (.app (valid l b s u xs.length) (.refl _)) (.refl _))
  apply Reduces.trans (select_bit b true _ _)
  apply Reduces.trans (.app (.refl _) (reduce_fold l b s a h e u xs))
  apply Reduces.trans (LinkedLists.map l _ ((sum xs).toList.map (word w)))
  cases sum xs with
  | none => exact .refl _
  | some z => exact .app (.app (.refl _) (wrap l v _)) (.refl _)

end LinkedSum

#print axioms LinkedSum.spec
#print axioms LinkedSum.valid
#print axioms LinkedSum.reduce_step
#print axioms LinkedSum.reduce_fold
#print axioms LinkedSum.reduce_sum
