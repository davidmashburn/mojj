import LinkedSum

/-!
A vector verb checks the input tag and rank, then returns a singleton.
Both Boolean and integer reductions pass through this same wrapper.
-/
namespace LinkedVector
open Bracket Bracket.Term LinkedLists LinkedBits

structure Laws (w : Env) : Prop where
  r_vector : ∀ tag atoms, w "vector" ·ₐ tag ·ₐ atoms ↠
    w "noun" ·ₐ tag ·ₐ (w "single" ·ₐ (w "length" ·ₐ atoms)) ·ₐ atoms
  r_vectorInput : ∀ accepts operation tag dims atoms,
    w "vectorInput" ·ₐ accepts ·ₐ operation ·ₐ tag ·ₐ dims ·ₐ atoms ↠
    w "and" ·ₐ (accepts ·ₐ tag) ·ₐ (w "isVector" ·ₐ dims) ·ₐ
      (w "single" ·ₐ (operation ·ₐ tag ·ₐ atoms)) ·ₐ w "nil"
  r_vectorVerb : ∀ accepts operation y, w "vectorVerb" ·ₐ accepts ·ₐ operation ·ₐ y ↠
    y ·ₐ (w "vectorInput" ·ₐ accepts ·ₐ operation)

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w) (h : Laws w)
include l h

theorem vector (tag : Term) (atoms : List Term) :
    w "vector" ·ₐ tag ·ₐ encode w atoms ↠ noun w tag [atoms.length] atoms := by
  apply Reduces.trans (h.r_vector _ _)
  exact .app (.app (.refl _) (.trans (.app (.refl _) (LinkedLists.length l atoms))
    (l.r_single _))) (.refl _)

include b in
theorem accept (accepts op tag : Term) (n : Nat) (atoms : List Term)
    (valid : w "and" ·ₐ (accepts ·ₐ tag) ·ₐ
      (w "isVector" ·ₐ encode w [unary w n]) ↠ bit w true) :
    w "vectorVerb" ·ₐ accepts ·ₐ op ·ₐ noun w tag [n] atoms ↠
      w "single" ·ₐ (op ·ₐ tag ·ₐ encode w atoms) := by
  apply Reduces.trans (h.r_vectorVerb _ _ _)
  apply Reduces.trans (l.r_noun _ _ _ _)
  apply Reduces.trans (h.r_vectorInput _ _ _ _ _)
  apply Reduces.trans (supply_reduces valid [_, _])
  exact select_bit b true _ _

end LinkedVector

#print axioms LinkedVector.vector
#print axioms LinkedVector.accept
