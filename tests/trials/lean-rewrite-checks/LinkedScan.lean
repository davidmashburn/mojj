import LinkedVector
import Init.Data.List.Scan.Lemmas

/-!
NumPy Int64 sum and cumsum on canonical integer vectors, including empty
vectors. Every addition is in BitVec 64, so overflow retains the low 64 bits.
The only source-link hypotheses are the saturated arrays.sk equations.
-/
namespace LinkedScan
open Bracket Bracket.Term LinkedLists LinkedBits LinkedAdder LinkedArithmetic LinkedScalar

structure Laws (w : Env) : Prop where
  r_wrapAdd : ∀ x y, w "wrapAdd" ·ₐ x ·ₐ y ↠ w "ripple" ·ₐ x ·ₐ y ·ₐ w "false"
  r_leftStep : ∀ recur f total x xs, w "leftStep" ·ₐ recur ·ₐ f ·ₐ total ·ₐ x ·ₐ xs ↠
    recur ·ₐ f ·ₐ (f ·ₐ total ·ₐ x) ·ₐ xs
  r_leftBody : ∀ recur f total xs, w "leftBody" ·ₐ recur ·ₐ f ·ₐ total ·ₐ xs ↠
    xs ·ₐ total ·ₐ (w "leftStep" ·ₐ recur ·ₐ f ·ₐ total)
  r_foldLeft : w "foldLeft" ↠ w "fix" ·ₐ w "leftBody"
  r_prefixNext : ∀ recur xs total, w "prefixNext" ·ₐ recur ·ₐ xs ·ₐ total ↠
    w "cons" ·ₐ total ·ₐ (recur ·ₐ total ·ₐ xs)
  r_prefixStep : ∀ recur f total x xs, w "prefixStep" ·ₐ recur ·ₐ f ·ₐ total ·ₐ x ·ₐ xs ↠
    w "prefixNext" ·ₐ (recur ·ₐ f) ·ₐ xs ·ₐ (f ·ₐ total ·ₐ x)
  r_prefixBody : ∀ recur f total xs, w "prefixBody" ·ₐ recur ·ₐ f ·ₐ total ·ₐ xs ↠
    xs ·ₐ w "nil" ·ₐ (w "prefixStep" ·ₐ recur ·ₐ f ·ₐ total)
  r_prefixes : w "prefixes" ↠ w "fix" ·ₐ w "prefixBody"
  r_prefixSums : w "prefixSums" ↠ w "prefixes" ·ₐ w "wrapAdd" ·ₐ w "zeros"
  r_cumsumOf : ∀ tag atoms, w "cumsumOf" ·ₐ tag ·ₐ atoms ↠
    w "vector" ·ₐ w "zero" ·ₐ (w "prefixSums" ·ₐ atoms)
  r_numpyCumsum : w "numpyCumsum" ↠ w "vectorVerb" ·ₐ w "isNil" ·ₐ w "cumsumOf"
  r_numpySumOf : ∀ tag atoms, w "numpySumOf" ·ₐ tag ·ₐ atoms ↠
    w "scalar" ·ₐ (w "foldLeft" ·ₐ w "wrapAdd" ·ₐ w "zeros" ·ₐ atoms)
  r_numpySum : w "numpySum" ↠ w "vectorVerb" ·ₐ w "isNil" ·ₐ w "numpySumOf"

def total (xs : List (BitVec 64)) : BitVec 64 := xs.foldl (· + ·) 0

/-- The signed mathematical total is reduced modulo 2^64. -/
theorem foldl_spec (initial : BitVec 64) (xs : List (BitVec 64)) :
    xs.foldl (· + ·) initial =
      BitVec.ofInt 64 (initial.toInt + (xs.map BitVec.toInt).sum) := by
  induction xs generalizing initial with
  | nil => simp
  | cons x xs ih =>
    simp only [List.foldl_cons, List.map_cons, List.sum_cons]
    rw [ih]
    simp only [BitVec.ofInt_add, BitVec.ofInt_toInt, BitVec.add_assoc]

theorem total_spec (xs : List (BitVec 64)) :
    total xs = BitVec.ofInt 64 ((xs.map BitVec.toInt).sum) := by
  simpa [total] using foldl_spec 0 xs

theorem total_signed (xs : List (BitVec 64)) :
    (total xs).toInt = ((xs.map BitVec.toInt).sum).bmod (2^64) := by
  rw [total_spec, BitVec.toInt_ofInt]

def prefixes (initial : BitVec 64) : List (BitVec 64) → List (BitVec 64)
  | [] => []
  | x :: xs => (initial + x) :: prefixes (initial + x) xs

theorem prefixes_eq_scanl (initial : BitVec 64) (xs : List (BitVec 64)) :
    initial :: prefixes initial xs = xs.scanl (· + ·) initial := by
  induction xs generalizing initial with
  | nil => simp [prefixes]
  | cons x xs ih => simpa only [prefixes, List.scanl_cons] using congrArg (initial :: ·) (ih (initial + x))

theorem prefixes_length (initial : BitVec 64) (xs : List (BitVec 64)) :
    (prefixes initial xs).length = xs.length := by
  have h := congrArg List.length (prefixes_eq_scanl initial xs)
  simp only [List.length_cons, List.length_scanl] at h
  omega

theorem prefix_value (initial : BitVec 64) (xs : List (BitVec 64))
    (i : Nat) (hi : i < xs.length) :
    (prefixes initial xs)[i]'(by rw [prefixes_length]; exact hi) =
      (xs.take (i + 1)).foldl (· + ·) initial := by
  have h := List.getElem_scanl (f := fun a b : BitVec 64 => a + b)
    (a := initial) (l := xs) (i := i + 1) (by simp; omega)
  simpa only [← prefixes_eq_scanl, List.getElem_cons_succ] using h

theorem prefix_signed (xs : List (BitVec 64)) (i : Nat) (hi : i < xs.length) :
    ((prefixes 0 xs)[i]'(by rw [prefixes_length]; exact hi)).toInt =
      (((xs.take (i + 1)).map BitVec.toInt).sum).bmod (2^64) := by
  rw [prefix_value 0 xs i hi, foldl_spec]
  simp

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (s : LinkedSign.Laws w) (a : LinkedAdder.Laws w) (v : LinkedScalar.Laws w)
  (e : LinkedExtent.Laws w) (u : LinkedSum.Laws w) (q : LinkedVector.Laws w) (h : Laws w)
include l b a h

theorem wrap_add (x y : BitVec 64) :
    w "wrapAdd" ·ₐ word w x ·ₐ word w y ↠ word w (x + y) := by
  apply Reduces.trans (h.r_wrapAdd _ _)
  simpa [word, bit, CheckedAddition.rippleWithCarry_spec] using ripple_words l b a x y false

theorem loop_left (initial : BitVec 64) (xs : List (BitVec 64)) :
    loop w (w "leftBody") ·ₐ w "wrapAdd" ·ₐ word w initial ·ₐ encode w (xs.map (word w)) ↠
      word w (xs.foldl (· + ·) initial) := by
  induction xs generalizing initial with
  | nil =>
    exact .trans (supply_reduces (unfold_loop l _) [_, _, _])
      (.trans (h.r_leftBody _ _ _ _) (l.r_nil _ _))
  | cons x xs ih =>
    apply Reduces.trans (supply_reduces (unfold_loop l _) [_, _, _])
    apply Reduces.trans (h.r_leftBody _ _ _ _)
    apply Reduces.trans (l.r_cons _ _ _ _)
    apply Reduces.trans (h.r_leftStep _ _ _ _ _)
    apply Reduces.trans (.app (.app (.refl _) (wrap_add l b a h initial x)) (.refl _))
    exact ih (initial + x)

include e in
theorem fold_sum (xs : List (BitVec 64)) :
    w "foldLeft" ·ₐ w "wrapAdd" ·ₐ w "zeros" ·ₐ encode w (xs.map (word w)) ↠
      word w (total xs) := by
  apply Reduces.trans (supply_reduces (.trans h.r_foldLeft (l.r_fix _)) [_, _, _])
  apply Reduces.trans (.app (.app (.refl _) (LinkedExtent.zeros l e)) (.refl _))
  exact loop_left l b a h 0 xs

theorem loop_prefixes (initial : BitVec 64) (xs : List (BitVec 64)) :
    loop w (w "prefixBody") ·ₐ w "wrapAdd" ·ₐ word w initial ·ₐ encode w (xs.map (word w)) ↠
      encode w ((prefixes initial xs).map (word w)) := by
  induction xs generalizing initial with
  | nil =>
    exact .trans (supply_reduces (unfold_loop l _) [_, _, _])
      (.trans (h.r_prefixBody _ _ _ _) (l.r_nil _ _))
  | cons x xs ih =>
    apply Reduces.trans (supply_reduces (unfold_loop l _) [_, _, _])
    apply Reduces.trans (h.r_prefixBody _ _ _ _)
    apply Reduces.trans (l.r_cons _ _ _ _)
    apply Reduces.trans (h.r_prefixStep _ _ _ _ _)
    apply Reduces.trans (.app (.refl _) (wrap_add l b a h initial x))
    apply Reduces.trans (h.r_prefixNext _ _ _)
    exact .app (.refl _) (ih (initial + x))

include e in
theorem prefix_sums (xs : List (BitVec 64)) :
    w "prefixSums" ·ₐ encode w (xs.map (word w)) ↠
      encode w ((prefixes 0 xs).map (word w)) := by
  apply Reduces.trans (.app h.r_prefixSums (.refl _))
  apply Reduces.trans (supply_reduces (.trans h.r_prefixes (l.r_fix _)) [_, _, _])
  apply Reduces.trans (.app (.app (.refl _) (LinkedExtent.zeros l e)) (.refl _))
  exact loop_prefixes l b a h 0 xs

include s u q in
omit a h in
theorem vector_verb (operation : Term) (xs : List (BitVec 64)) :
    w "vectorVerb" ·ₐ w "isNil" ·ₐ operation ·ₐ LinkedSum.vector w xs ↠
      w "single" ·ₐ (operation ·ₐ unary w 0 ·ₐ encode w (xs.map (word w))) := by
  exact LinkedVector.accept l b q _ _ _ _ _ (LinkedSum.valid l b s u xs.length)

include s v e u q

theorem numpy_sum (xs : List (BitVec 64)) :
    w "numpySum" ·ₐ LinkedSum.vector w xs ↠ encode w [int64 w (total xs)] := by
  apply Reduces.trans (.app h.r_numpySum (.refl _))
  apply Reduces.trans (vector_verb l b s u q _ xs)
  apply Reduces.trans (.app (.refl _) (h.r_numpySumOf _ _))
  apply Reduces.trans (.app (.refl _) (.app (.refl _) (fold_sum l b a e h xs)))
  apply Reduces.trans (.app (.refl _) (wrap l v _))
  exact l.r_single _

omit v in
theorem numpy_cumsum (xs : List (BitVec 64)) :
    w "numpyCumsum" ·ₐ LinkedSum.vector w xs ↠
      encode w [LinkedSum.vector w (prefixes 0 xs)] := by
  apply Reduces.trans (.app h.r_numpyCumsum (.refl _))
  apply Reduces.trans (vector_verb l b s u q _ xs)
  apply Reduces.trans (.app (.refl _) (h.r_cumsumOf _ _))
  apply Reduces.trans (.app (.refl _) (.app (.app (.refl _) l.r_zero) (prefix_sums l b a e h xs)))
  apply Reduces.trans (.app (.refl _) (LinkedVector.vector l q _ _))
  simpa [LinkedSum.vector, List.length_map, noun, unary, encode] using l.r_single
    (noun w (unary w 0) [(prefixes 0 xs).length] ((prefixes 0 xs).map (word w)))

end LinkedScan

#print axioms LinkedScan.total_spec
#print axioms LinkedScan.total_signed
#print axioms LinkedScan.prefix_signed
#print axioms LinkedScan.prefixes_eq_scanl
#print axioms LinkedScan.prefix_value
#print axioms LinkedScan.wrap_add
#print axioms LinkedScan.fold_sum
#print axioms LinkedScan.prefix_sums
#print axioms LinkedScan.numpy_sum
#print axioms LinkedScan.numpy_cumsum
