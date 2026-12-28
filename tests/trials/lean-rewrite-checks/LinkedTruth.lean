import LinkedOrder
import LinkedVector

/-!
Boolean vector truth reductions linked to the source equations of arrays.sk.
Each canonical atom is one selector bit; the output is a rank-zero Boolean
noun, wrapped in the successful singleton result. The empty vector yields
false for any and true for all. These are compatible S/K tree reductions;
they do not specify evaluation strategy, resource bounds, or other dtypes.
-/
namespace LinkedTruth
open Bracket Bracket.Term LinkedLists LinkedBits

structure Laws (w : Env) : Prop where
  r_rest : ∀ x xs, w "rest" ·ₐ x ·ₐ xs ↠ xs
  r_tail : ∀ xs, w "tail" ·ₐ xs ↠ xs ·ₐ w "nil" ·ₐ w "rest"
  r_isBoolTag : ∀ t, w "isBoolTag" ·ₐ t ↠
    w "and" ·ₐ (w "not" ·ₐ (w "isNil" ·ₐ (w "tail" ·ₐ t))) ·ₐ
      (w "isNil" ·ₐ (w "tail" ·ₐ (w "tail" ·ₐ t)))
  r_anyOf : ∀ t xs, w "anyOf" ·ₐ t ·ₐ xs ↠
    w "boolScalar" ·ₐ (w "single" ·ₐ
      (w "fold" ·ₐ w "or" ·ₐ w "false" ·ₐ (w "map" ·ₐ w "head" ·ₐ xs)))
  r_allOf : ∀ t xs, w "allOf" ·ₐ t ·ₐ xs ↠
    w "boolScalar" ·ₐ (w "single" ·ₐ
      (w "fold" ·ₐ w "and" ·ₐ w "true" ·ₐ (w "map" ·ₐ w "head" ·ₐ xs)))
  r_numpyAny : w "numpyAny" ↠ w "vectorVerb" ·ₐ w "isBoolTag" ·ₐ w "anyOf"
  r_numpyAll : w "numpyAll" ↠ w "vectorVerb" ·ₐ w "isBoolTag" ·ₐ w "allOf"

def atom (w : Env) (x : Bool) := encode w [bit w x]

def vector (w : Env) (xs : List Bool) :=
  noun w (unary w 2) [xs.length] (xs.map (atom w))

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (s : LinkedSign.Laws w) (v : LinkedScalar.Laws w)
  (o : LinkedOrder.Laws w) (u : LinkedSum.Laws w) (q : LinkedVector.Laws w) (h : Laws w)

include l h in
theorem tail_cons (x : Term) (xs : List Term) :
    w "tail" ·ₐ encode w (x :: xs) ↠ encode w xs :=
  .trans (h.r_tail _) (.trans (l.r_cons _ _ _ _) (h.r_rest _ _))

include l b s h in
theorem bool_tag : w "isBoolTag" ·ₐ unary w 2 ↠ bit w true := by
  have one : w "tail" ·ₐ unary w 2 ↠ unary w 1 := tail_cons l h _ _
  have zero : w "tail" ·ₐ (w "tail" ·ₐ unary w 2) ↠ unary w 0 :=
    .trans (.app (.refl _) one) (tail_cons l h _ _)
  apply Reduces.trans (h.r_isBoolTag _)
  apply Reduces.trans (.app (.app (.refl _)
    (.trans (.app (.refl _) (.trans (.app (.refl _) one)
      (LinkedSign.empty l s [w "true"]))) (not_reduces b false)))
    (.trans (.app (.refl _) zero) (LinkedSign.empty l s [])))
  exact and_reduces b true true

include l b s u h in
theorem valid (n : Nat) :
    w "and" ·ₐ (w "isBoolTag" ·ₐ unary w 2) ·ₐ
      (w "isVector" ·ₐ encode w [unary w n]) ↠ bit w true := by
  have rank : w "isVector" ·ₐ encode w [unary w n] ↠ bit w true :=
    .trans (u.r_isVector _) (.trans (l.r_cons _ _ _ _)
      (.trans (u.r_vectorTail _ _) (LinkedSign.empty l s [])))
  exact .trans (.app (.app (.refl _) (bool_tag l b s h)) rank)
    (and_reduces b true true)

include l b s u q h in
theorem vector_verb (op : Term) (xs : List Bool) :
    w "vectorVerb" ·ₐ w "isBoolTag" ·ₐ op ·ₐ vector w xs ↠
      encode w [op ·ₐ unary w 2 ·ₐ encode w (xs.map (atom w))] := by
  exact .trans (LinkedVector.accept l b q _ _ _ _ _ (valid l b s u h xs.length))
    (l.r_single _)

include l v in
theorem heads (xs : List Bool) :
    w "map" ·ₐ w "head" ·ₐ encode w (xs.map (atom w)) ↠
      encode w (xs.map (bit w)) := by
  apply Reduces.trans (LinkedLists.map l _ _)
  induction xs with
  | nil => exact .refl _
  | cons x xs ih =>
    exact .app (.app (.refl _) (LinkedScalar.head l v (bit w x))) ih

include l b in
theorem fold_any (xs : List Bool) :
    w "fold" ·ₐ w "or" ·ₐ w "false" ·ₐ encode w (xs.map (bit w)) ↠
      bit w (xs.any id) := by
  apply Reduces.trans (LinkedLists.fold l _ _ _)
  induction xs with
  | nil => exact .refl _
  | cons x xs ih =>
    exact .trans (.app (.refl _) ih) (or_reduces b x (xs.any id))

include l b in
theorem fold_all (xs : List Bool) :
    w "fold" ·ₐ w "and" ·ₐ w "true" ·ₐ encode w (xs.map (bit w)) ↠
      bit w (xs.all id) := by
  apply Reduces.trans (LinkedLists.fold l _ _ _)
  induction xs with
  | nil => exact .refl _
  | cons x xs ih =>
    exact .trans (.app (.refl _) ih) (and_reduces b x (xs.all id))

include l o in
theorem wrap (r : Bool) :
    w "boolScalar" ·ₐ atom w r ↠ noun w (unary w 2) [] [atom w r] := by
  have tag : w "succ" ·ₐ w "one" ↠ unary w 2 :=
    .app l.r_succ (.trans l.r_one (.app l.r_succ l.r_zero))
  exact .trans (o.r_boolScalar _)
    (.app (.app (.app (.refl _) tag) (.refl _)) (l.r_single _))

include l b v o h in
theorem any_of (tag : Term) (xs : List Bool) :
    w "anyOf" ·ₐ tag ·ₐ encode w (xs.map (atom w)) ↠
      noun w (unary w 2) [] [atom w (xs.any id)] := by
  have bits := Reduces.trans (.app (.refl _) (heads l v xs)) (fold_any l b xs)
  apply Reduces.trans (h.r_anyOf _ _)
  apply Reduces.trans (.app (.refl _)
    (.trans (.app (.refl _) bits) (l.r_single _)))
  exact wrap l o _

include l b v o h in
theorem all_of (tag : Term) (xs : List Bool) :
    w "allOf" ·ₐ tag ·ₐ encode w (xs.map (atom w)) ↠
      noun w (unary w 2) [] [atom w (xs.all id)] := by
  have bits := Reduces.trans (.app (.refl _) (heads l v xs)) (fold_all l b xs)
  apply Reduces.trans (h.r_allOf _ _)
  apply Reduces.trans (.app (.refl _)
    (.trans (.app (.refl _) bits) (l.r_single _)))
  exact wrap l o _

include l b s v o u q h

theorem reduce_any (xs : List Bool) :
    w "numpyAny" ·ₐ vector w xs ↠ LinkedOrder.answer w (xs.any id) :=
  .trans (.app h.r_numpyAny (.refl _))
    (.trans (vector_verb l b s u q h _ xs)
      (.app (.app (.refl _) (any_of l b v o h _ xs)) (.refl _)))

theorem reduce_all (xs : List Bool) :
    w "numpyAll" ·ₐ vector w xs ↠ LinkedOrder.answer w (xs.all id) :=
  .trans (.app h.r_numpyAll (.refl _))
    (.trans (vector_verb l b s u q h _ xs)
      (.app (.app (.refl _) (all_of l b v o h _ xs)) (.refl _)))

theorem empty :
    (w "numpyAny" ·ₐ vector w [] ↠ LinkedOrder.answer w false) ∧
    (w "numpyAll" ·ₐ vector w [] ↠ LinkedOrder.answer w true) :=
  ⟨reduce_any l b s v o u q h [], reduce_all l b s v o u q h []⟩

end LinkedTruth

#print axioms LinkedTruth.tail_cons
#print axioms LinkedTruth.bool_tag
#print axioms LinkedTruth.valid
#print axioms LinkedTruth.vector_verb
#print axioms LinkedTruth.heads
#print axioms LinkedTruth.fold_any
#print axioms LinkedTruth.fold_all
#print axioms LinkedTruth.wrap
#print axioms LinkedTruth.any_of
#print axioms LinkedTruth.all_of
#print axioms LinkedTruth.reduce_any
#print axioms LinkedTruth.reduce_all
#print axioms LinkedTruth.empty
