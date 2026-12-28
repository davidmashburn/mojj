import LinkedExtent

/-!
Whole-noun shape and tally from the source equations of arrays.sk.
Tags and atom payloads of the input are unrestricted; dimensions are finite
lists of encoded naturals. The output has the integer tag and 64-bit words.
Scalar tally is one; any non-scalar tally is its leading extent.
-/
namespace LinkedShape
open Bracket Bracket.Term LinkedLists LinkedBits LinkedAdder LinkedArithmetic

structure Laws (w : Env) : Prop where
  r_shapeOf : ∀ tag dims atoms, w "shapeOf" ·ₐ tag ·ₐ dims ·ₐ atoms ↠
    w "noun" ·ₐ w "zero" ·ₐ (w "single" ·ₐ (w "length" ·ₐ dims)) ·ₐ
      (w "map" ·ₐ w "intBits" ·ₐ dims)
  r_leading : ∀ dims, w "leading" ·ₐ dims ↠ dims ·ₐ w "one" ·ₐ w "first"
  r_tallyOf : ∀ tag dims atoms, w "tallyOf" ·ₐ tag ·ₐ dims ·ₐ atoms ↠
    w "noun" ·ₐ w "zero" ·ₐ w "nil" ·ₐ
      (w "single" ·ₐ (w "intBits" ·ₐ (w "leading" ·ₐ dims)))
  r_shape : ∀ y, w "shape" ·ₐ y ↠ y ·ₐ w "shapeOf"
  r_tally : ∀ y, w "tally" ·ₐ y ↠ y ·ₐ w "tallyOf"

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (e : LinkedExtent.Laws w) (v : LinkedScalar.Laws w) (h : Laws w)
include l b e

theorem map_intBits (dims : List Nat) :
    w "map" ·ₐ w "intBits" ·ₐ encode w (dims.map (unary w)) ↠
      encode w (dims.map (fun n => word w (BitVec.ofNat 64 n))) := by
  apply Reduces.trans (LinkedLists.map l _ _)
  rw [List.map_map]
  induction dims with
  | nil => exact .refl _
  | cons n dims ih => exact .app (.app (.refl _) (LinkedExtent.intBits l b e n)) ih

include h in
theorem shape (tag : Term) (dims : List Nat) (atoms : List Term) :
    w "shape" ·ₐ noun w tag dims atoms ↠
      noun w (unary w 0) [dims.length]
        (dims.map (fun n => word w (BitVec.ofNat 64 n))) := by
  have rank : w "length" ·ₐ encode w (dims.map (unary w)) ↠ unary w dims.length := by
    simpa only [List.length_map] using LinkedLists.length l (dims.map (unary w))
  apply Reduces.trans (h.r_shape _)
  apply Reduces.trans (l.r_noun _ _ _ _)
  apply Reduces.trans (h.r_shapeOf _ _ _)
  exact .app (.app (.app (.refl _) l.r_zero)
    (.trans (l.r_single _) (.app (.app (.refl _) rank) (.refl _))))
    (map_intBits l b e dims)

omit b e in
include v h in
theorem leading (dims : List Nat) :
    w "leading" ·ₐ encode w (dims.map (unary w)) ↠ unary w (dims.headD 1) := by
  apply Reduces.trans (h.r_leading _)
  cases dims with
  | nil => exact .trans (l.r_nil _ _) (.trans l.r_one (.app l.r_succ l.r_zero))
  | cons n dims => exact .trans (l.r_cons _ _ _ _) (v.r_first _ _)

include v h in
theorem tally (tag : Term) (dims : List Nat) (atoms : List Term) :
    w "tally" ·ₐ noun w tag dims atoms ↠
      noun w (unary w 0) [] [word w (BitVec.ofNat 64 (dims.headD 1))] := by
  have extent := Reduces.trans (.app (.refl (w "intBits")) (leading l v h dims))
    (LinkedExtent.intBits l b e (dims.headD 1))
  apply Reduces.trans (h.r_tally _)
  apply Reduces.trans (l.r_noun _ _ _ _)
  apply Reduces.trans (h.r_tallyOf _ _ _)
  exact .app (.app (.app (.refl _) l.r_zero) (.refl _))
    (.trans (l.r_single _) (.app (.app (.refl _) extent) (.refl _)))

end LinkedShape

#print axioms LinkedShape.map_intBits
#print axioms LinkedShape.shape
#print axioms LinkedShape.leading
#print axioms LinkedShape.tally
