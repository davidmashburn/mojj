import ObservedInt
import LinkedTruth
import LinkedScan

/-!
The same decoder distinguishes Boolean scalars, signed Int64 scalars and
Int64 vectors, including the empty vector. Every successful read exposes
the specified payload, even when a reducer leaves some fields unevaluated.
-/
namespace ObservedVector
open Bracket Bracket.Term Observations LinkedAdder LinkedArithmetic

variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)
  (s : LinkedSign.Laws w) (a : LinkedAdder.Laws w) (v : LinkedScalar.Laws w)
  (o : LinkedOrder.Laws w) (u : LinkedSum.Laws w) (q : LinkedVector.Laws w)
  (h : LinkedTruth.Laws w) (e : LinkedExtent.Laws w) (c : LinkedScan.Laws w)

def boolean (r : Bool) : Payload := ⟨2, [], [[r]]⟩

def integers (xs : List (BitVec 64)) : Payload := ⟨0, [xs.length], xs.map bits⟩

include l b

theorem read_bool {t : Term} {r : Bool} (p : t ↠ LinkedOrder.answer w r)
    (ys : List Payload) : ReadsList ReadsNoun t ys ↔ ys = [boolean r] :=
  read_after p (read_list l (read_noun l b) [boolean r]) ys

theorem read_vector {t : Term} {xs : List (BitVec 64)}
    (p : t ↠ LinkedLists.encode w [LinkedSum.vector w xs]) (ys : List Payload) :
    ReadsList ReadsNoun t ys ↔ ys = [integers xs] := by
  apply read_after p
  have r := read_list l (read_noun l b) [integers xs]
  simp only [List.map_cons, List.map_nil, integers, pack, List.map_map,
    Function.comp_def] at r
  exact r

include s u q

section Truth
include v o h

theorem any (xs : List Bool) (ys : List Payload) :
    ReadsList ReadsNoun (w "numpyAny" ·ₐ LinkedTruth.vector w xs) ys ↔
      ys = [boolean (xs.any id)] :=
  read_bool l b (LinkedTruth.reduce_any l b s v o u q h xs) ys

theorem all (xs : List Bool) (ys : List Payload) :
    ReadsList ReadsNoun (w "numpyAll" ·ₐ LinkedTruth.vector w xs) ys ↔
      ys = [boolean (xs.all id)] :=
  read_bool l b (LinkedTruth.reduce_all l b s v o u q h xs) ys
end Truth

include a e c

include v in
theorem sum (xs : List (BitVec 64)) (z : Option Int) :
    ObservedInt.Reads (w "numpySum" ·ₐ LinkedSum.vector w xs) z ↔
      z = some (((xs.map BitVec.toInt).sum).bmod (2^64)) := by
  have p := LinkedScan.numpy_sum l b s a v e u q c xs
  rw [ObservedInt.answer l b (r := some (LinkedScan.total xs)) p, Option.map_some,
      LinkedScan.total_signed]

theorem scan (xs : List (BitVec 64)) (ys : List Payload) :
    ReadsList ReadsNoun (w "numpyCumsum" ·ₐ LinkedSum.vector w xs) ys ↔
      ys = [integers (LinkedScan.prefixes 0 xs)] :=
  read_vector l b (LinkedScan.numpy_cumsum l b s a e u q c xs) ys

end ObservedVector

#print axioms ObservedVector.read_bool
#print axioms ObservedVector.read_vector
#print axioms ObservedVector.any
#print axioms ObservedVector.all
#print axioms ObservedVector.sum
#print axioms ObservedVector.scan
