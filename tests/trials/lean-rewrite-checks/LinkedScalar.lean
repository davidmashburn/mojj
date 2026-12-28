import LinkedSign

/-!
The common scalar wrapper for checked arithmetic and comparisons.
The input nouns have the integer tag, no axes and exactly one atom.
-/
namespace LinkedScalar
open Bracket Bracket.Term LinkedLists LinkedBits

structure Laws (w : Env) : Prop where
  r_first : ∀ x xs, w "first" ·ₐ x ·ₐ xs ↠ x
  r_head : ∀ xs, w "head" ·ₐ xs ↠ xs ·ₐ w "nil" ·ₐ w "first"
  r_scalar : ∀ x, w "scalar" ·ₐ x ↠ w "noun" ·ₐ w "zero" ·ₐ w "nil" ·ₐ (w "single" ·ₐ x)
  r_isIntScalar : ∀ t d, w "isIntScalar" ·ₐ t ·ₐ d ↠
    w "and" ·ₐ (w "isNil" ·ₐ t) ·ₐ (w "isNil" ·ₐ d)
  r_scalarRight : ∀ f op x t d xs, w "scalarRight" ·ₐ f ·ₐ op ·ₐ x ·ₐ t ·ₐ d ·ₐ xs ↠
    w "isIntScalar" ·ₐ t ·ₐ d ·ₐ (w "map" ·ₐ f ·ₐ (op ·ₐ x ·ₐ (w "head" ·ₐ xs))) ·ₐ w "nil"
  r_scalarLeft : ∀ f op y t d xs, w "scalarLeft" ·ₐ f ·ₐ op ·ₐ y ·ₐ t ·ₐ d ·ₐ xs ↠
    w "isIntScalar" ·ₐ t ·ₐ d ·ₐ (y ·ₐ (w "scalarRight" ·ₐ f ·ₐ op ·ₐ (w "head" ·ₐ xs))) ·ₐ w "nil"
  r_scalarDyadWith : ∀ f op x y, w "scalarDyadWith" ·ₐ f ·ₐ op ·ₐ x ·ₐ y ↠
    x ·ₐ (w "scalarLeft" ·ₐ f ·ₐ op ·ₐ y)
  r_scalarDyad : w "scalarDyad" ↠ w "scalarDyadWith" ·ₐ w "scalar"

def scalar (w : Env) (x : Term) := noun w (unary w 0) [] [x]

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (s : LinkedSign.Laws w) (v : Laws w)
include l v

theorem head (x : Term) : w "head" ·ₐ encode w [x] ↠ x :=
  .trans (v.r_head _) (.trans (l.r_cons _ _ _ _) (v.r_first _ _))

theorem wrap (x : Term) : w "scalar" ·ₐ x ↠ scalar w x :=
  .trans (v.r_scalar _) (.app (.app (.app (.refl _) l.r_zero) (.refl _)) (l.r_single _))

include b s

theorem accept (yes no : Term) :
    w "isIntScalar" ·ₐ w "nil" ·ₐ w "nil" ·ₐ yes ·ₐ no ↠ yes := by
  have nil := LinkedSign.empty l s []
  have valid : w "isIntScalar" ·ₐ w "nil" ·ₐ w "nil" ↠ bit w true :=
    .trans (v.r_isIntScalar _ _) (.trans (.app (.app (.refl _) nil) nil)
      (and_reduces b true true))
  exact .trans (supply_reduces valid [yes, no]) (select_bit b true _ _)

theorem dyad (f op x y : Term) :
    w "scalarDyadWith" ·ₐ f ·ₐ op ·ₐ scalar w x ·ₐ scalar w y ↠
      w "map" ·ₐ f ·ₐ (op ·ₐ x ·ₐ y) := by
  apply Reduces.trans (v.r_scalarDyadWith _ _ _ _)
  apply Reduces.trans (l.r_noun _ _ _ _)
  apply Reduces.trans (v.r_scalarLeft _ _ _ _ _ _)
  apply Reduces.trans (accept l b s v _ _)
  apply Reduces.trans (l.r_noun _ _ _ _)
  apply Reduces.trans (v.r_scalarRight _ _ _ _ _ _)
  apply Reduces.trans (accept l b s v _ _)
  exact .app (.refl _) (.app (.app (.refl _) (head l v x)) (head l v y))

theorem checked (op x y : Term) (out : List Term)
    (run : op ·ₐ x ·ₐ y ↠ encode w out) :
    w "scalarDyad" ·ₐ op ·ₐ scalar w x ·ₐ scalar w y ↠ encode w (out.map (scalar w)) := by
  apply Reduces.trans (supply_reduces v.r_scalarDyad [op, scalar w x, scalar w y])
  apply Reduces.trans (dyad l b s v _ _ _ _)
  apply Reduces.trans (.app (.refl _) run)
  apply Reduces.trans (LinkedLists.map l _ out)
  clear run
  induction out with
  | nil => exact .refl _
  | cons z zs ih => exact .app (.app (.refl _) (wrap l v z)) ih

end LinkedScalar

#print axioms LinkedScalar.head
#print axioms LinkedScalar.wrap
#print axioms LinkedScalar.accept
#print axioms LinkedScalar.dyad
#print axioms LinkedScalar.checked
