import Bracket

/-!
Finite Scott lists and structural noun operations on linked S/K terms.
The hypotheses are exactly the saturated equations from arrays.sk.
check_bracket.py constructs this witness from the compiled graph.
No reduction under an unapplied lambda or assumption of termination
for arbitrary terms is needed.
-/
namespace LinkedLists
open Bracket Bracket.Term

structure Laws (w : Env) : Prop where
  r_unroll : ∀ f x, w "unroll" ·ₐ f ·ₐ x ↠ f ·ₐ (x ·ₐ x)
  r_fix : ∀ f, w "fix" ·ₐ f ↠ w "unroll" ·ₐ f ·ₐ (w "unroll" ·ₐ f)
  r_nil : ∀ z k, w "nil" ·ₐ z ·ₐ k ↠ z
  r_cons : ∀ x xs z k, w "cons" ·ₐ x ·ₐ xs ·ₐ z ·ₐ k ↠ k ·ₐ x ·ₐ xs
  r_single : ∀ x, w "single" ·ₐ x ↠ w "cons" ·ₐ x ·ₐ w "nil"
  r_foldStep : ∀ g f z x xs, w "foldStep" ·ₐ g ·ₐ f ·ₐ z ·ₐ x ·ₐ xs ↠
    f ·ₐ x ·ₐ (g ·ₐ f ·ₐ z ·ₐ xs)
  r_foldBody : ∀ g f z xs, w "foldBody" ·ₐ g ·ₐ f ·ₐ z ·ₐ xs ↠
    xs ·ₐ z ·ₐ (w "foldStep" ·ₐ g ·ₐ f ·ₐ z)
  r_fold : w "fold" ↠ w "fix" ·ₐ w "foldBody"
  r_append : ∀ xs ys, w "append" ·ₐ xs ·ₐ ys ↠ w "fold" ·ₐ w "cons" ·ₐ ys ·ₐ xs
  r_snoc : ∀ x xs, w "snoc" ·ₐ x ·ₐ xs ↠ w "append" ·ₐ xs ·ₐ (w "single" ·ₐ x)
  r_reverse : w "reverse" ↠ w "fold" ·ₐ w "snoc" ·ₐ w "nil"
  r_mapStep : ∀ f x xs, w "mapStep" ·ₐ f ·ₐ x ·ₐ xs ↠ w "cons" ·ₐ (f ·ₐ x) ·ₐ xs
  r_map : ∀ f, w "map" ·ₐ f ↠ w "fold" ·ₐ (w "mapStep" ·ₐ f) ·ₐ w "nil"
  r_zero : w "zero" ↠ w "nil"
  r_succ : w "succ" ↠ w "cons" ·ₐ w "true"
  r_one : w "one" ↠ w "succ" ·ₐ w "zero"
  r_ignoreThen : ∀ f x y, w "ignoreThen" ·ₐ f ·ₐ x ·ₐ y ↠ f ·ₐ y
  r_length : w "length" ↠ w "fold" ·ₐ (w "ignoreThen" ·ₐ w "succ") ·ₐ w "zero"
  r_noun : ∀ tag dims atoms use, w "noun" ·ₐ tag ·ₐ dims ·ₐ atoms ·ₐ use ↠
    use ·ₐ tag ·ₐ dims ·ₐ atoms
  r_ravelOf : ∀ tag dims atoms, w "ravelOf" ·ₐ tag ·ₐ dims ·ₐ atoms ↠
    w "noun" ·ₐ tag ·ₐ (w "single" ·ₐ (w "length" ·ₐ atoms)) ·ₐ atoms
  r_ravel : ∀ y, w "ravel" ·ₐ y ↠ y ·ₐ w "ravelOf"
  r_itemizeOf : ∀ tag dims atoms, w "itemizeOf" ·ₐ tag ·ₐ dims ·ₐ atoms ↠
    w "noun" ·ₐ tag ·ₐ (w "cons" ·ₐ w "one" ·ₐ dims) ·ₐ atoms
  r_itemize : ∀ y, w "itemize" ·ₐ y ↠ y ·ₐ w "itemizeOf"

def encode (w : Env) (xs : List Term) : Term :=
  xs.foldr (fun x tail => w "cons" ·ₐ x ·ₐ tail) (w "nil")

def unary (w : Env) (n : Nat) := encode w (List.replicate n (w "true"))

def noun (w : Env) (tag : Term) (dims : List Nat) (atoms : List Term) :=
  w "noun" ·ₐ tag ·ₐ encode w (dims.map (unary w)) ·ₐ encode w atoms

def loop (w : Env) (f : Term) := w "unroll" ·ₐ f ·ₐ (w "unroll" ·ₐ f)

variable {w : Env} (h : Laws w)
include h

theorem unfold_loop (f : Term) : loop w f ↠ f ·ₐ loop w f :=
  h.r_unroll _ _

theorem loop_fold (f z : Term) (xs : List Term) :
    loop w (w "foldBody") ·ₐ f ·ₐ z ·ₐ encode w xs ↠
      xs.foldr (fun x acc => f ·ₐ x ·ₐ acc) z := by
  induction xs with
  | nil =>
    exact .trans (supply_reduces (unfold_loop h (w "foldBody")) [f, z, encode w []])
      (.trans (h.r_foldBody _ _ _ _) (h.r_nil _ _))
  | cons x xs ih =>
    exact .trans (supply_reduces (unfold_loop h (w "foldBody")) [f, z, encode w (x :: xs)])
      (.trans (h.r_foldBody _ _ _ _) (.trans (h.r_cons _ _ _ _)
        (.trans (h.r_foldStep _ _ _ _ _) (.app (.refl _) ih))))

theorem fold (f z : Term) (xs : List Term) :
    w "fold" ·ₐ f ·ₐ z ·ₐ encode w xs ↠ xs.foldr (fun x acc => f ·ₐ x ·ₐ acc) z :=
  .trans (supply_reduces (.trans h.r_fold (h.r_fix _)) [f, z, encode w xs])
    (loop_fold h f z xs)

theorem append (xs ys : List Term) :
    w "append" ·ₐ encode w xs ·ₐ encode w ys ↠ encode w (xs ++ ys) := by
  unfold encode
  rw [List.foldr_append]
  exact .trans (h.r_append _ _) (fold h _ _ xs)

theorem map (f : Term) (xs : List Term) :
    w "map" ·ₐ f ·ₐ encode w xs ↠ encode w (xs.map (fun x => f ·ₐ x)) := by
  apply Reduces.trans (.app (h.r_map f) (.refl _))
  apply Reduces.trans (fold h _ _ xs)
  induction xs with
  | nil => exact .refl _
  | cons x xs ih => exact .trans (h.r_mapStep _ _ _) (.app (.refl _) ih)

theorem reverse (xs : List Term) :
    w "reverse" ·ₐ encode w xs ↠ encode w xs.reverse := by
  apply Reduces.trans (.app h.r_reverse (.refl _))
  apply Reduces.trans (fold h _ _ xs)
  induction xs with
  | nil => exact .refl _
  | cons x xs ih =>
    rw [List.reverse_cons]
    exact .trans (h.r_snoc _ _) (.trans (.app (.app (.refl _) ih) (h.r_single x))
      (append h xs.reverse [x]))

theorem length (xs : List Term) :
    w "length" ·ₐ encode w xs ↠ unary w xs.length := by
  apply Reduces.trans (.app h.r_length (.refl _))
  apply Reduces.trans (fold h _ _ xs)
  induction xs with
  | nil => exact h.r_zero
  | cons x xs ih => exact .trans (h.r_ignoreThen _ _ _) (.app h.r_succ ih)

theorem ravel (tag : Term) (dims : List Nat) (atoms : List Term) :
    w "ravel" ·ₐ noun w tag dims atoms ↠ noun w tag [atoms.length] atoms :=
  .trans (h.r_ravel _) (.trans (h.r_noun _ _ _ _) (.trans (h.r_ravelOf _ _ _)
    (.app (.app (.refl _) (.trans (h.r_single _)
      (.app (.app (.refl _) (length h atoms)) (.refl _)))) (.refl _))))

theorem itemize (tag : Term) (dims : List Nat) (atoms : List Term) :
    w "itemize" ·ₐ noun w tag dims atoms ↠ noun w tag (1 :: dims) atoms := by
  have one : w "one" ↠ unary w 1 := .trans h.r_one (.app h.r_succ h.r_zero)
  exact .trans (h.r_itemize _) (.trans (h.r_noun _ _ _ _) (.trans (h.r_itemizeOf _ _ _)
    (.app (.app (.refl _) (.app (.app (.refl _) one) (.refl _))) (.refl _))))

end LinkedLists

#print axioms LinkedLists.unfold_loop
#print axioms LinkedLists.loop_fold
#print axioms LinkedLists.fold
#print axioms LinkedLists.append
#print axioms LinkedLists.map
#print axioms LinkedLists.reverse
#print axioms LinkedLists.length
#print axioms LinkedLists.ravel
#print axioms LinkedLists.itemize
