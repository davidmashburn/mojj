import LinkedLists
import LinkedBits

/-!
Read the last bit of a little-endian word by following Scott tails.
An empty list uses the source definition's default of false.
-/
namespace LinkedSign
open Bracket Bracket.Term LinkedLists LinkedBits

structure Laws (w : Env) : Prop where
  r_never : ∀ x xs, w "never" ·ₐ x ·ₐ xs ↠ w "false"
  r_isNil : ∀ xs, w "isNil" ·ₐ xs ↠ xs ·ₐ w "true" ·ₐ w "never"
  r_signStep : ∀ g x xs, w "signStep" ·ₐ g ·ₐ x ·ₐ xs ↠
    w "isNil" ·ₐ xs ·ₐ x ·ₐ (g ·ₐ xs)
  r_signBody : ∀ g xs, w "signBody" ·ₐ g ·ₐ xs ↠
    xs ·ₐ w "false" ·ₐ (w "signStep" ·ₐ g)
  r_sign : w "sign" ↠ w "fix" ·ₐ w "signBody"

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w) (s : Laws w)
include l s

theorem empty (xs : List Term) :
    w "isNil" ·ₐ encode w xs ↠ bit w xs.isEmpty := by
  apply Reduces.trans (s.r_isNil _)
  cases xs with
  | nil => exact l.r_nil _ _
  | cons x xs => exact .trans (l.r_cons _ _ _ _) (s.r_never _ _)

include b

theorem last (xs : List Term) :
    loop w (w "signBody") ·ₐ encode w xs ↠ xs.getD (xs.length - 1) (w "false") := by
  induction xs with
  | nil =>
    exact .trans (.app (unfold_loop l _) (.refl _))
      (.trans (s.r_signBody _ _) (l.r_nil _ _))
  | cons x xs ih =>
    apply Reduces.trans (.app (unfold_loop l _) (.refl _))
    apply Reduces.trans (s.r_signBody _ _)
    apply Reduces.trans (l.r_cons _ _ _ _)
    apply Reduces.trans (s.r_signStep _ _ _)
    apply Reduces.trans (supply_reduces (empty l s xs) [x, loop w (w "signBody") ·ₐ encode w xs])
    apply Reduces.trans (select_bit b xs.isEmpty _ _)
    cases xs with
    | nil => exact .refl _
    | cons y ys => exact ih

theorem sign (xs : List Term) :
    w "sign" ·ₐ encode w xs ↠ xs.getD (xs.length - 1) (w "false") :=
  .trans (.app (.trans s.r_sign (l.r_fix _)) (.refl _)) (last l b s xs)

end LinkedSign

#print axioms LinkedSign.empty
#print axioms LinkedSign.last
#print axioms LinkedSign.sign
