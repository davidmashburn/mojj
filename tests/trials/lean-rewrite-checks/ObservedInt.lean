import Observations

/-!
Decode a successful scalar as a signed little-endian word. An empty list
reports failure. A malformed payload is neither a scalar nor a failure.
-/
namespace ObservedInt
open Bracket Bracket.Term Observations LinkedAdder LinkedArithmetic CheckedAddition

def scalar : Payload → Option Int
  | ⟨0, [], [bs]⟩ =>
    if bs.length = 64 then some ((BitVec.ofBoolListLE bs).setWidth 64).toInt else none
  | _ => none

def Reads (t : Term) (answer : Option Int) :=
  ∃ ys, ReadsList ReadsNoun t ys ∧ ys.mapM scalar = some answer.toList

theorem roundtrip (x : BitVec n) : (BitVec.ofBoolListLE (bits x)).setWidth n = x := by
  apply BitVec.eq_of_getLsbD_eq
  intro i hi
  simp only [BitVec.getLsbD_setWidth, BitVec.getLsbD_ofBoolListLE, hi, decide_true,
    Bool.true_and, bits_getD]

theorem decode (r : Option (BitVec 64)) :
    (output r).mapM scalar = some (r.map BitVec.toInt).toList := by
  cases r with
  | none => rfl
  | some x => simp [output, scalar, roundtrip]

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (s : LinkedSign.Laws w) (a : LinkedAdder.Laws w) (v : LinkedScalar.Laws w)
  (h : LinkedArithmetic.Laws w) (e : LinkedExtent.Laws w) (u : LinkedSum.Laws w)
include l b

theorem answer {t : Term} {r : Option (BitVec 64)} (p : t ↠ result w r) (y : Option Int) :
    Reads t y ↔ y = r.map BitVec.toInt := by
  constructor
  · rintro ⟨ys, hy, eq⟩
    rw [(read_result l b p ys).mp hy, decode] at eq
    cases y <;> cases r <;> simp_all
  · rintro rfl
    exact ⟨_, (read_result l b p _).mpr rfl, decode r⟩

def checked (z : Int) : Option Int :=
  if z < -(2^63) ∨ 2^63 ≤ z then none else some z

omit l b in
theorem checked_eq {r : Option (BitVec 64)} {z : Int}
    (bad : r = none ↔ z < -(2^63) ∨ 2^63 ≤ z)
    (good : ∀ a, r = some a → a.toInt = z) : r.map BitVec.toInt = checked z := by
  unfold checked
  simp only [← bad]
  cases r with
  | none => rfl
  | some x => simp [good x rfl]

include s a v h

theorem add (x y : BitVec 64) (z : Option Int) :
    Reads (w "add" ·ₐ int64 w x ·ₐ int64 w y) z ↔ z = checked (x.toInt + y.toInt) := by
  rw [answer l b (LinkedArithmetic.add l b s a v h x y),
      checked_eq (checkedAdd_none_iff x y) (checkedAdd_success_exact x y)]

theorem subtract (x y : BitVec 64) (z : Option Int) :
    Reads (w "subtract" ·ₐ int64 w x ·ₐ int64 w y) z ↔ z = checked (x.toInt - y.toInt) := by
  rw [answer l b (LinkedArithmetic.subtract l b s a v h x y),
      checked_eq (checkedSub_none_iff x y) (checkedSub_success_exact x y)]

open LinkedSum
include e u

theorem reduce (xs : List (BitVec 64)) (z : Option Int) :
    Reads (w "sum" ·ₐ vector w xs) z ↔
      (z = none ∧ ¬ safe xs) ∨ (z = some (total xs) ∧ safe xs) := by
  rw [answer l b (reduce_sum l b s a v h e u xs)]
  have spec := LinkedSum.spec xs
  cases eq : sum xs with
  | none =>
    rw [eq] at spec
    simp [show ¬ safe xs from spec]
  | some x =>
    rw [eq] at spec
    simp [spec.1, spec.2]

end ObservedInt

#print axioms ObservedInt.roundtrip
#print axioms ObservedInt.answer
#print axioms ObservedInt.add
#print axioms ObservedInt.subtract
#print axioms ObservedInt.reduce
