import LinkedArithmetic

/-!
Compare signed words by testing the sign bits first. Only words
with the same sign need the sign of their difference. The scalar
comparisons wrap the decision in a one-bit atom with the Boolean tag.
-/
namespace LinkedOrder
open Bracket Bracket.Term LinkedLists LinkedBits LinkedScalar LinkedArithmetic CheckedAddition

structure Laws (w : Env) : Prop where
  r_lessSigns : ∀ x y u v, w "lessSigns" ·ₐ x ·ₐ y ·ₐ u ·ₐ v ↠
    w "xor" ·ₐ u ·ₐ v ·ₐ u ·ₐ
      (w "sign" ·ₐ (w "ripple" ·ₐ x ·ₐ (w "map" ·ₐ w "not" ·ₐ y) ·ₐ w "true"))
  r_lessBit : ∀ x y, w "lessBit" ·ₐ x ·ₐ y ↠
    w "lessSigns" ·ₐ x ·ₐ y ·ₐ (w "sign" ·ₐ x) ·ₐ (w "sign" ·ₐ y)
  r_boolScalar : ∀ x, w "boolScalar" ·ₐ x ↠
    w "noun" ·ₐ (w "succ" ·ₐ w "one") ·ₐ w "nil" ·ₐ (w "single" ·ₐ x)
  r_comparisonAtoms : ∀ f x y, w "comparisonAtoms" ·ₐ f ·ₐ x ·ₐ y ↠
    w "single" ·ₐ (w "single" ·ₐ (f ·ₐ x ·ₐ y))
  r_comparison : ∀ f, w "comparison" ·ₐ f ↠
    w "scalarDyadWith" ·ₐ w "boolScalar" ·ₐ (w "comparisonAtoms" ·ₐ f)
  r_swap : ∀ f x y, w "swap" ·ₐ f ·ₐ x ·ₐ y ↠ f ·ₐ y ·ₐ x
  r_deny : ∀ f x y, w "deny" ·ₐ f ·ₐ x ·ₐ y ↠ w "not" ·ₐ (f ·ₐ x ·ₐ y)
  r_greaterBit : w "greaterBit" ↠ w "swap" ·ₐ w "lessBit"
  r_unequalBit : ∀ x y, w "unequalBit" ·ₐ x ·ₐ y ↠
    w "or" ·ₐ (w "lessBit" ·ₐ x ·ₐ y) ·ₐ (w "greaterBit" ·ₐ x ·ₐ y)
  r_less : w "less" ↠ w "comparison" ·ₐ w "lessBit"
  r_greater : w "greater" ↠ w "comparison" ·ₐ w "greaterBit"
  r_lessEqual : w "lessEqual" ↠ w "comparison" ·ₐ (w "deny" ·ₐ w "greaterBit")
  r_greaterEqual : w "greaterEqual" ↠ w "comparison" ·ₐ (w "deny" ·ₐ w "lessBit")
  r_unequal : w "unequal" ↠ w "comparison" ·ₐ w "unequalBit"
  r_equal : w "equal" ↠ w "comparison" ·ₐ (w "deny" ·ₐ w "unequalBit")
  r_minimumAtoms : ∀ x y, w "minimumAtoms" ·ₐ x ·ₐ y ↠
    w "single" ·ₐ (w "lessBit" ·ₐ x ·ₐ y ·ₐ x ·ₐ y)
  r_maximumAtoms : ∀ x y, w "maximumAtoms" ·ₐ x ·ₐ y ↠
    w "single" ·ₐ (w "lessBit" ·ₐ x ·ₐ y ·ₐ y ·ₐ x)
  r_minimum : w "minimum" ↠ w "scalarDyad" ·ₐ w "minimumAtoms"
  r_maximum : w "maximum" ↠ w "scalarDyad" ·ₐ w "maximumAtoms"

def answer (w : Env) (r : Bool) :=
  encode w [noun w (unary w 2) [] [encode w [bit w r]]]

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (s : LinkedSign.Laws w) (a : LinkedAdder.Laws w) (v : LinkedScalar.Laws w) (h : Laws w)

include b h in
theorem deny (f x y : Term) (r : Bool) (run : f ·ₐ x ·ₐ y ↠ bit w r) :
    w "deny" ·ₐ f ·ₐ x ·ₐ y ↠ bit w (!r) :=
  .trans (h.r_deny _ _ _) (.trans (.app (.refl _) run) (not_reduces b r))

include l b s h

include a in
theorem less_bit (x y : BitVec n) :
    w "lessBit" ·ₐ word w x ·ₐ word w y ↠ bit w (lessBit x y) := by
  apply Reduces.trans (h.r_lessBit _ _)
  apply Reduces.trans (.app (.app (.refl _) (sign_word l b s x)) (sign_word l b s y))
  apply Reduces.trans (h.r_lessSigns _ _ _ _)
  apply Reduces.trans (.app (.app (xor_reduces b x.msb y.msb) (.refl _)) (.refl _))
  apply Reduces.trans (select_bit b _ _ _)
  unfold lessBit
  split
  · exact .refl _
  · exact .trans (.app (.refl _) (subtract_word l b a x y)) (sign_word l b s _)

include v

theorem compare (op f : Term) (x y : BitVec 64) (r : Bool)
    (entry : op ↠ w "comparison" ·ₐ f) (run : f ·ₐ word w x ·ₐ word w y ↠ bit w r) :
    op ·ₐ int64 w x ·ₐ int64 w y ↠ answer w r := by
  apply Reduces.trans (supply_reduces (.trans entry (h.r_comparison _)) [int64 w x, int64 w y])
  apply Reduces.trans (dyad l b s v _ _ _ _)
  have cell : w "comparisonAtoms" ·ₐ f ·ₐ word w x ·ₐ word w y ↠
      encode w [encode w [bit w r]] :=
    .trans (h.r_comparisonAtoms _ _ _) (.trans (l.r_single _)
      (.app (.app (.refl _) (.trans (.app (.refl _) run) (l.r_single _))) (.refl _)))
  apply Reduces.trans (.app (.refl _) cell)
  apply Reduces.trans (LinkedLists.map l _ [encode w [bit w r]])
  have tag : w "succ" ·ₐ w "one" ↠ unary w 2 :=
    .app l.r_succ (.trans l.r_one (.app l.r_succ l.r_zero))
  exact .app (.app (.refl _) (.trans (h.r_boolScalar _)
    (.app (.app (.app (.refl _) tag) (.refl _)) (l.r_single _)))) (.refl _)

include a

theorem comparisons (x y : BitVec 64) :
    (w "less" ·ₐ int64 w x ·ₐ int64 w y ↠ answer w (decide (x.toInt < y.toInt))) ∧
    (w "greater" ·ₐ int64 w x ·ₐ int64 w y ↠ answer w (decide (x.toInt > y.toInt))) ∧
    (w "lessEqual" ·ₐ int64 w x ·ₐ int64 w y ↠ answer w (decide (x.toInt ≤ y.toInt))) ∧
    (w "greaterEqual" ·ₐ int64 w x ·ₐ int64 w y ↠ answer w (decide (x.toInt ≥ y.toInt))) ∧
    (w "unequal" ·ₐ int64 w x ·ₐ int64 w y ↠ answer w (decide (x.toInt ≠ y.toInt))) ∧
    (w "equal" ·ₐ int64 w x ·ₐ int64 w y ↠ answer w (decide (x.toInt = y.toInt))) := by
  have lt := less_bit l b s a h x y
  have gt : w "greaterBit" ·ₐ word w x ·ₐ word w y ↠ bit w (lessBit y x) :=
    .trans (supply_reduces h.r_greaterBit [word w x, word w y])
      (.trans (h.r_swap _ _ _) (less_bit l b s a h y x))
  have ne : w "unequalBit" ·ₐ word w x ·ₐ word w y ↠ bit w (lessBit x y || lessBit y x) :=
    .trans (h.r_unequalBit _ _) (.trans (.app (.app (.refl _) lt) gt) (or_reduces b _ _))
  have eqn {r : Bool} {p : Prop} [Decidable p] (e : r = true ↔ p) : decide p = r :=
    Bool.eq_iff_iff.mpr (by simpa only [decide_eq_true_eq] using e.symm)
  obtain ⟨g, le, ge, u, e⟩ := comparisons_exact x y
  rw [eqn (lessBit_iff x y), eqn g, eqn le, eqn ge, eqn u, eqn e]
  exact ⟨compare l b s v h _ _ _ _ _ h.r_less lt,
    compare l b s v h _ _ _ _ _ h.r_greater gt,
    compare l b s v h _ _ _ _ _ h.r_lessEqual (deny b h _ _ _ _ gt),
    compare l b s v h _ _ _ _ _ h.r_greaterEqual (deny b h _ _ _ _ lt),
    compare l b s v h _ _ _ _ _ h.r_unequal ne,
    compare l b s v h _ _ _ _ _ h.r_equal (deny b h _ _ _ _ ne)⟩

theorem choose (x y yes no : BitVec 64) (op f : Term)
    (entry : op ↠ w "scalarDyad" ·ₐ f)
    (rule : f ·ₐ word w x ·ₐ word w y ↠ w "single" ·ₐ
      (w "lessBit" ·ₐ word w x ·ₐ word w y ·ₐ word w yes ·ₐ word w no)) :
    op ·ₐ int64 w x ·ₐ int64 w y ↠ result w (some (if lessBit x y then yes else no)) := by
  have pick : f ·ₐ word w x ·ₐ word w y ↠ encode w [word w (if lessBit x y then yes else no)] := by
    apply Reduces.trans rule
    apply Reduces.trans (.app (.refl _) (supply_reduces (less_bit l b s a h x y)
      [word w yes, word w no]))
    apply Reduces.trans (.app (.refl _) (select_bit b _ _ _))
    split <;> exact l.r_single _
  exact .trans (supply_reduces entry [int64 w x, int64 w y])
    (checked l b s v _ _ _ _ pick)

theorem extrema (x y : BitVec 64) :
    (w "minimum" ·ₐ int64 w x ·ₐ int64 w y ↠
      result w (some (if lessBit x y then x else y))) ∧
    (w "maximum" ·ₐ int64 w x ·ₐ int64 w y ↠
      result w (some (if lessBit x y then y else x))) :=
  ⟨choose l b s a v h x y x y _ _ h.r_minimum (h.r_minimumAtoms _ _),
   choose l b s a v h x y y x _ _ h.r_maximum (h.r_maximumAtoms _ _)⟩

end LinkedOrder

#print axioms LinkedOrder.deny
#print axioms LinkedOrder.less_bit
#print axioms LinkedOrder.compare
#print axioms LinkedOrder.comparisons
#print axioms LinkedOrder.choose
#print axioms LinkedOrder.extrema
