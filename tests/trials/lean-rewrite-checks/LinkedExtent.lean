import LinkedArithmetic

/-!
Natural extents become fixed-width, little-endian Int64 words under the
source equations of arrays.sk. Arithmetic is modulo 2^64, including
extents exceeding the signed range. The source equation witness is the
only graph-link assumption; conclusions concern compatible SK reduction.
-/
namespace LinkedExtent
open Bracket Bracket.Term LinkedLists LinkedBits LinkedAdder LinkedArithmetic

structure Laws (w : Env) : Prop where
  r_twice : ∀ f x, w "twice" ·ₐ f ·ₐ x ↠ f ·ₐ (f ·ₐ x)
  r_double : ∀ xs, w "double" ·ₐ xs ↠ w "append" ·ₐ xs ·ₐ xs
  r_quadruple : w "quadruple" ↠ w "twice" ·ₐ w "double"
  r_zeros : w "zeros" ↠ w "quadruple" ·ₐ (w "quadruple" ·ₐ
    (w "quadruple" ·ₐ (w "single" ·ₐ w "false")))
  r_carry : ∀ recur bit bits, w "carry" ·ₐ recur ·ₐ bit ·ₐ bits ↠
    w "cons" ·ₐ (w "not" ·ₐ bit) ·ₐ (bit ·ₐ (recur ·ₐ bits) ·ₐ bits)
  r_incBody : ∀ recur bits, w "incBody" ·ₐ recur ·ₐ bits ↠
    bits ·ₐ w "nil" ·ₐ (w "carry" ·ₐ recur)
  r_inc : w "inc" ↠ w "fix" ·ₐ w "incBody"
  r_intBits : w "intBits" ↠ w "fold" ·ₐ (w "ignoreThen" ·ₐ w "inc") ·ₐ w "zeros"

def incList : List Bool → List Bool
  | [] => []
  | bit :: bits => (!bit) :: (if bit then incList bits else bits)

theorem ripple_zero (xs : List Bool) :
    rippleList xs (List.replicate xs.length false) false = xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    cases x <;> simp [List.replicate_succ, rippleList, CheckedAddition.sumBit,
      CheckedAddition.carryBit, ih]

theorem incList_ripple (xs : List Bool) :
    incList xs = rippleList xs (List.replicate xs.length false) true := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    cases x <;> simp [List.replicate_succ, incList, rippleList, CheckedAddition.sumBit,
      CheckedAddition.carryBit, ripple_zero, ih]

theorem bits_zero (n : Nat) : bits (0 : BitVec n) = List.replicate n false := by
  have hz : (0 : BitVec n).getLsbD = fun _ => false :=
    funext fun _ => BitVec.getLsbD_zero
  rw [bits, hz, List.map_const', List.length_range]

theorem incList_word (x : BitVec n) : incList (bits x) = bits (x + 1) := by
  rw [incList_ripple, bits_length, ← bits_zero, rippleList_words]
  simp only [CheckedAddition.rippleWithCarry_spec, BitVec.add_zero,
    BitVec.ofBool_true, BitVec.ofNat_eq_ofNat]
  rw [BitVec.setWidth_ofNat_one_eq_ofNat_one_of_lt (by decide)]

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w) (h : Laws w)
include l h

theorem double (xs : List Bool) :
    w "double" ·ₐ encodeBits w xs ↠ encodeBits w (xs ++ xs) := by
  apply Reduces.trans (h.r_double _)
  simpa [encodeBits, List.map_append] using LinkedLists.append l
    (xs.map (bit w)) (xs.map (bit w))

theorem double_zeros (n : Nat) :
    w "double" ·ₐ encodeBits w (List.replicate n false) ↠
      encodeBits w (List.replicate (n + n) false) := by
  simpa only [List.replicate_append_replicate] using double l h (List.replicate n false)

theorem quadruple_zeros (n : Nat) :
    w "quadruple" ·ₐ encodeBits w (List.replicate n false) ↠
      encodeBits w (List.replicate ((n+n)+(n+n)) false) := by
  exact .trans (.app h.r_quadruple (.refl _))
    (.trans (h.r_twice _ _) (.trans (.app (.refl _) (double_zeros l h n))
      (double_zeros l h (n+n))))

theorem zeros : w "zeros" ↠ word w (0 : BitVec 64) := by
  have seed : w "single" ·ₐ w "false" ↠ encodeBits w (List.replicate 1 false) :=
    l.r_single _
  have four := Reduces.trans (.app (.refl (w "quadruple")) seed) (quadruple_zeros l h 1)
  have sixteen := Reduces.trans (.app (.refl (w "quadruple")) four) (quadruple_zeros l h 4)
  have sixtyfour := Reduces.trans (.app (.refl (w "quadruple")) sixteen) (quadruple_zeros l h 16)
  rw [word, bits_zero]
  exact .trans h.r_zeros sixtyfour

include b

theorem loop_inc (xs : List Bool) :
    loop w (w "incBody") ·ₐ encodeBits w xs ↠ encodeBits w (incList xs) := by
  induction xs with
  | nil =>
    exact .trans (.app (unfold_loop l _) (.refl _))
      (.trans (h.r_incBody _ _) (l.r_nil _ _))
  | cons x xs ih =>
    apply Reduces.trans (.app (unfold_loop l _) (.refl _))
    apply Reduces.trans (h.r_incBody _ _)
    apply Reduces.trans (l.r_cons _ _ _ _)
    apply Reduces.trans (h.r_carry _ _ _)
    apply Reduces.app (.app (.refl _) (not_reduces b x))
    apply Reduces.trans (select_bit b x _ _)
    cases x with
    | false => exact .refl _
    | true => exact ih

theorem inc (xs : List Bool) :
    w "inc" ·ₐ encodeBits w xs ↠ encodeBits w (incList xs) :=
  .trans (.app (.trans h.r_inc (l.r_fix _)) (.refl _)) (loop_inc l b h xs)

theorem inc_word (x : BitVec n) :
    w "inc" ·ₐ word w x ↠ word w (x + 1) := by
  unfold word
  rw [← incList_word]
  exact inc l b h (bits x)

theorem intBits_fold (n : Nat) :
    (List.replicate n (w "true")).foldr
      (fun x acc => w "ignoreThen" ·ₐ w "inc" ·ₐ x ·ₐ acc) (w "zeros") ↠
      word w (BitVec.ofNat 64 n) := by
  induction n with
  | zero => exact zeros l h
  | succ n ih =>
    apply Reduces.trans (l.r_ignoreThen _ _ _)
    apply Reduces.trans (.app (.refl _) ih)
    simpa only [Nat.succ_eq_add_one, BitVec.ofNat_add, BitVec.ofNat_eq_ofNat] using
      inc_word l b h (BitVec.ofNat 64 n)

theorem intBits (n : Nat) :
    w "intBits" ·ₐ unary w n ↠ word w (BitVec.ofNat 64 n) :=
  .trans (.app h.r_intBits (.refl _))
    (.trans (LinkedLists.fold l _ _ _) (intBits_fold l b h n))

end LinkedExtent

#print axioms LinkedExtent.incList_word
#print axioms LinkedExtent.zeros
#print axioms LinkedExtent.inc
#print axioms LinkedExtent.inc_word
#print axioms LinkedExtent.intBits
